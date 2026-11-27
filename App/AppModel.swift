import AppKit
import BandalertsCore
import Observation

struct Account: Codable, Identifiable, Equatable {
    var id: UUID
    var label: String
    var isTestMode: Bool
}

/// Owns accounts, the poll loop, and the latest readings. Keys stay in Keychain; only an
/// in-memory copy is held while the app runs, so Keychain isn't hit every 30 seconds.
@MainActor @Observable
final class AppModel {
    static let pollInterval: Duration = .seconds(30)
    /// Ask the widget to reload at least this often even if nothing changed, so its "as of" time stays honest.
    static let widgetHeartbeat: TimeInterval = 15 * 60

    private(set) var accounts: [Account] = []
    private(set) var readings: [UUID: AccountReading] = [:]
    private(set) var now = Date()
    private(set) var isRefreshing = false
    private(set) var isPaused = false
    private(set) var panelVisible = false

    @ObservationIgnored let panel = PanelController()
    @ObservationIgnored private let settingsWindow = SettingsWindowController()
    @ObservationIgnored private let keychain = KeychainStore()
    @ObservationIgnored private let accountStore = AccountStore()
    @ObservationIgnored private let widgetBridge = WidgetBridge()
    @ObservationIgnored private var keyCache: [UUID: String] = [:]
    @ObservationIgnored private var poll: PollLoop?
    @ObservationIgnored private var power: PowerObserver?

    init() {
        accounts = accountStore.load()
        for a in accounts { readings[a.id] = AccountReading(id: a.id, label: a.label) }
    }

    var summary: Summary {
        Summary.make(accounts.compactMap { readings[$0.id] }, now: now)
    }

    var lastUpdated: Date? {
        readings.values.compactMap { $0.net.lastGood?.fetchedAt }.max()
    }

    func start() {
        panel.attach(model: self)
        panelVisible = panel.isVisible
        power = PowerObserver { [weak self] paused in self?.setPaused(paused) }
        let poll = PollLoop(interval: Self.pollInterval) { [weak self] in await self?.refreshAll() }
        self.poll = poll
        poll.start()
    }

    func showSettings() {
        settingsWindow.show(model: self)
    }

    // MARK: Panel

    func togglePanel() {
        panel.toggleVisible()
        panelVisible = panel.isVisible
    }

    // MARK: Polling (see PollLoop: kicks never cancel an in-flight refresh)

    private func setPaused(_ paused: Bool) {
        poll?.setPaused(paused)
        isPaused = paused
    }

    func refreshNow() {
        guard !isPaused else { return }
        poll?.kick()
    }

    private func refreshAll() async {
        isRefreshing = true
        defer { isRefreshing = false }
        now = Date()
        let tickTime = now

        var jobs: [(AccountReading, StripeClient?)] = []
        for account in accounts {
            let reading = readings[account.id] ?? AccountReading(id: account.id, label: account.label)
            jobs.append((reading, client(for: account.id)))
        }

        let results = await withTaskGroup(of: AccountReading.self) { group in
            for (reading, client) in jobs {
                group.addTask {
                    guard let client else {
                        var missing = reading
                        missing.net.recordFailure("Key not found in Keychain. Remove and re-add this account.")
                        missing.mrr.recordFailure("Key not found in Keychain.")
                        return missing
                    }
                    return await AccountFetcher.refresh(reading, client: client, now: tickTime)
                }
            }
            var out: [AccountReading] = []
            for await r in group { out.append(r) }
            return out
        }

        // Accounts may have been removed or renamed while the requests were in flight.
        for var r in results {
            guard let account = accounts.first(where: { $0.id == r.id }) else { continue }
            r.label = account.label
            readings[r.id] = r
        }
        now = Date()
        publishToWidget()
    }

    private func publishToWidget() {
        widgetBridge.publish(WidgetSnapshot(summary: summary, now: now), heartbeat: Self.widgetHeartbeat)
    }

    private func client(for id: UUID) -> StripeClient? {
        if keyCache[id] == nil { keyCache[id] = try? keychain.read(account: id) }
        return keyCache[id].map { StripeClient(apiKey: $0) }
    }

    // MARK: Accounts

    enum AddError: LocalizedError {
        case emptyLabel, notRestricted
        var errorDescription: String? {
            switch self {
            case .emptyLabel: "Give the account a name."
            case .notRestricted: "Use a restricted key (starts with rk_live_ or rk_test_) with read access to Balance, Charges and Subscriptions. Full secret keys (sk_) aren't accepted."
            }
        }
    }

    /// Checks the key against Stripe, then stores it in Keychain. Nothing is saved if the check fails.
    func addAccount(label rawLabel: String, key rawKey: String) async throws {
        let label = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty else { throw AddError.emptyLabel }
        guard key.hasPrefix("rk_live_") || key.hasPrefix("rk_test_") else { throw AddError.notRestricted }

        try await StripeClient(apiKey: key).checkAccess()

        let account = Account(id: UUID(), label: label, isTestMode: key.hasPrefix("rk_test_"))
        try keychain.save(key, account: account.id)
        keyCache[account.id] = key
        accounts.append(account)
        readings[account.id] = AccountReading(id: account.id, label: label)
        accountStore.save(accounts)
        refreshNow()
    }

    func rename(_ id: UUID, to rawLabel: String) {
        let label = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, let i = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[i].label = label
        readings[id]?.label = label
        accountStore.save(accounts)
        publishToWidget()
    }

    func removeAccount(_ id: UUID) {
        try? keychain.delete(account: id)
        keyCache[id] = nil
        accounts.removeAll { $0.id == id }
        readings[id] = nil
        accountStore.save(accounts)
        publishToWidget()
    }

    func move(from source: IndexSet, to destination: Int) {
        accounts.move(fromOffsets: source, toOffset: destination)
        accountStore.save(accounts)
    }
}

/// Account ids and labels only (no keys) in UserDefaults.
struct AccountStore {
    private let defaultsKey = "accounts.v1"

    func load() -> [Account] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let accounts = try? JSONDecoder().decode([Account].self, from: data) else { return [] }
        return accounts
    }

    func save(_ accounts: [Account]) {
        if let data = try? JSONEncoder().encode(accounts) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
