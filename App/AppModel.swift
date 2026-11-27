import AppKit
import SwiftUI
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
    /// Older than this (three missed polls) and a value counts as stale, even with no error.
    static let maxDataAge: TimeInterval = 90

    private(set) var accounts: [Account] = []
    private(set) var readings: [UUID: AccountReading] = [:]
    /// When the latest refresh ran. Only moves when a refresh runs.
    private(set) var now = Date()
    /// Wall clock, moved every minute by `tick()` whether or not refreshes run.
    private(set) var clock = Date()
    private(set) var isRefreshing = false
    private(set) var isPaused = false
    /// Today's sales across all accounts, newest first.
    private(set) var sales: [Sale] = []
    /// Some account had more sales today than one Stripe page, so the count is a lower bound.
    private(set) var salesHaveMore = false
    /// Why sales can't be shown for some account (usually a missing key permission).
    private(set) var salesError: String?

    /// Called with each refresh's new sales, oldest first. Never called for sales that
    /// happened before the app started watching.
    @ObservationIgnored var onNewSales: (([Sale]) -> Void)?
    /// Called when a goal is crossed (never for one already passed at launch).
    @ObservationIgnored var onGoal: ((GoalEvent, String) -> Void)?
    /// Called once a day at the evening summary time.
    @ObservationIgnored var onSummaryDue: ((DaySummary) -> Void)?
    @ObservationIgnored private var goalTracker = GoalTracker()

    @ObservationIgnored let prefs = Preferences()
    @ObservationIgnored let layout = DeskLayout()
    /// Which screen the Band Alerts window shows. Everything lives in that one window.
    var screen: AppScreen = .desk
    /// Set by the app delegate: brings the Band Alerts window forward.
    @ObservationIgnored var revealWindow: () -> Void = {}
    /// Set by the app delegate: shows a sample sale card.
    @ObservationIgnored var showSampleSale: () -> Void = {}
    @ObservationIgnored private let keychain = KeychainStore()
    @ObservationIgnored private let accountStore = AccountStore()
    @ObservationIgnored private var salesTracker = SalesTracker()
    @ObservationIgnored private var salesPages: [UUID: (start: Date, page: SalesPage)] = [:]
    @ObservationIgnored private var salesErrors: [UUID: String] = [:]
    @ObservationIgnored private var keyCache: [UUID: String] = [:]
    @ObservationIgnored private var poll: PollLoop?
    @ObservationIgnored private var power: PowerObserver?

    init() {
        accounts = accountStore.load()
        for a in accounts { readings[a.id] = AccountReading(id: a.id, label: a.label) }
    }

    #if DEBUG
    /// Sample state for rendering the widgets in development (`--render-widgets <dir>`). Never in release builds.
    func loadRenderSample(salesCount: Int) {
        let window = DayWindow.containing(.now)
        let names = ["Main product": 81240 as Int64, "Side project": 9600]
        accounts = names.keys.sorted().map { Account(id: UUID(), label: $0, isTestMode: true) }
        for a in accounts {
            var r = AccountReading(id: a.id, label: a.label)
            r.net.recordSuccess(NetSnapshot(byCurrency: ["usd": names[a.label]!], settlementCurrencies: ["usd"], window: window, fetchedAt: .now))
            let lastWeek = Baseline.window(for: .now)
            r.baseline.recordSuccess(BaselineDay(
                transactions: [BalanceTransaction(id: "b-\(a.label)", amount: names[a.label]! * 4 / 5, currency: "usd",
                                                  created: lastWeek.startUnix + 1, type: "charge", reportingCategory: "charge")],
                window: lastWeek, fetchedAt: .now))
            readings[a.id] = r
        }
        let people = [("Sarah", "Austin, US", "Pro monthly", Int64(4900), Sale.Kind.new),
                      ("Marc", "Lyon, FR", "Starter yearly", 1900, .renewal),
                      ("Priya", "London, GB", "Team annual", 49000, .new)]
        sales = (0..<salesCount).map { i in
            let p = people[i % people.count]
            return Sale(id: "s\(i)", accountLabel: i % 2 == 0 ? "Main product" : "Side project", amount: p.3, currency: "usd",
                        created: Date.now.addingTimeInterval(Double(-i * 600)), kind: p.4,
                        customerFirstName: p.0, place: p.1, plan: p.2)
        }
        now = .now
    }
    #endif

    /// What the desk widgets draw.
    var widgetSnapshot: WidgetSnapshot {
        WidgetSnapshot(summary: summary, sales: sales, salesHaveMore: salesHaveMore, salesError: salesError, now: now)
    }

    var summary: Summary {
        Summary.make(visibleAccounts.compactMap { readings[$0.id] }, now: now)
    }

    // MARK: Account switcher

    /// The accounts the desk and menu bar show: all of them, or the one picked in the switcher.
    var visibleAccounts: [Account] {
        guard let id = prefs.accountFilter, let one = accounts.first(where: { $0.id == id }) else { return accounts }
        return [one]
    }

    /// "All accounts", or the picked account's name.
    var visibleAccountsTitle: String {
        visibleAccounts.count == accounts.count ? "All accounts" : (visibleAccounts.first?.label ?? "All accounts")
    }

    func showAccount(_ id: UUID?) {
        prefs.accountFilter = id
        publishSales()
    }

    // MARK: Goals and summary

    /// Progress toward the next MRR milestone (or the custom MRR goal).
    var mrrGoal: Goals.Progress? {
        guard let mrr = summary.mrr else { return nil }
        return Goals.Progress(current: mrr, target: Goals.mrrTarget(for: mrr, custom: prefs.mrrGoal))
    }

    /// Progress toward today's revenue goal, when one is set.
    var dailyGoal: Goals.Progress? {
        guard let goal = prefs.dailyGoal, goal > 0 else { return nil }
        return Goals.Progress(current: summary.total ?? 0, target: goal)
    }

    var daySummary: DaySummary {
        DaySummary.make(summary: summary, sales: sales, salesHaveMore: salesHaveMore, mrrGoal: mrrGoal)
    }

    /// Shows the summary on the desk, as a dialog.
    func showSummary() {
        withAnimation(DS.Motion.standard) { screen = .summary }
        revealWindow()
    }

    /// Called every minute: at the chosen evening time, once a day, a summary card slides in.
    func checkEveningSummary(at date: Date = .now) {
        guard prefs.summaryEnabled, !accounts.isEmpty else { return }
        let cal = Calendar.current
        let minutes = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        let today = cal.startOfDay(for: date)
        guard minutes >= prefs.summaryMinutes, prefs.summaryLastShown.map({ $0 < today }) ?? true else { return }
        prefs.summaryLastShown = today
        onSummaryDue?(daySummary)
    }

    /// The time to judge freshness and "is it still today" against: the later of the two clocks.
    var wallClock: Date { max(now, clock) }

    /// Today's total failed to refresh or has gone too long without one.
    var totalIsStale: Bool { summary.totalIsStale || Freshness.isOutdated(summary.totalAsOf, at: wallClock, maxAge: Self.maxDataAge) }

    /// Called every minute: moves the wall clock and checks for the evening summary.
    func tick(at date: Date = .now) {
        clock = date
        checkEveningSummary(at: date)
    }

    var lastUpdated: Date? {
        readings.values.compactMap { $0.net.lastGood?.fetchedAt }.max()
    }

    func start() {
        power = PowerObserver { [weak self] paused in self?.setPaused(paused) }
        let poll = PollLoop(interval: Self.pollInterval) { [weak self] in await self?.refreshAll() }
        self.poll = poll
        poll.start()
    }

    func showSettings(_ tab: SettingsTab = .accounts) {
        withAnimation(DS.Motion.standard) { screen = .settings(tab) }
        revealWindow()
    }

    func showDesk() {
        withAnimation(DS.Motion.standard) { screen = .desk }
        revealWindow()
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

        let dayStart = DayWindow.containing(tickTime).start
        let salesJobs = accounts.map { a in
            (id: a.id, label: a.label, client: jobs.first { $0.0.id == a.id }?.1,
             known: salesPages[a.id]?.page.productNames ?? [:])
        }
        async let salesResults = Self.fetchSales(salesJobs, since: dayStart)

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

        var fresh: [Sale] = []
        for (id, result) in await salesResults {
            guard let account = accounts.first(where: { $0.id == id }) else { continue }
            switch result {
            case .success(var page):
                for i in page.sales.indices {
                    page.sales[i].accountLabel = account.label
                    page.sales[i].accountID = id
                }
                salesPages[id] = (dayStart, page)
                salesErrors[id] = nil
                fresh += salesTracker.newSales(page.sales, account: id)
            case .failure(let error) where AccountFetcher.isCancellation(error):
                break
            case .failure(let error):
                salesErrors[id] = Self.salesMessage(for: error)
            }
        }
        now = Date()
        publishSales()
        if !fresh.isEmpty { onNewSales?(fresh.sorted { $0.created < $1.created }) }

        // Goals follow everything (not the switcher): crossing one is news for the whole business.
        let all = Summary.make(accounts.compactMap { readings[$0.id] }, now: now)
        for event in goalTracker.check(mrr: all.mrr, customMRRGoal: prefs.mrrGoal, todayTotal: all.total,
                                       dailyGoal: prefs.dailyGoal, day: DayWindow.containing(now)) {
            onGoal?(event, all.totalCurrency)
        }
        checkEveningSummary()
    }

    private func publishSales() {
        let dayStart = DayWindow.containing(now).start
        let ids = Set(visibleAccounts.map(\.id))
        let today = salesPages.filter { $0.value.start == dayStart && ids.contains($0.key) }
        sales = today.values.flatMap(\.page.sales).sorted { $0.created > $1.created }
        salesHaveMore = today.values.contains { $0.page.hasMore }
        salesError = visibleAccounts.lazy.compactMap { self.salesErrors[$0.id] }.first
    }

    private nonisolated static func fetchSales(
        _ jobs: [(id: UUID, label: String, client: StripeClient?, known: [String: String])], since: Date
    ) async -> [(UUID, Result<SalesPage, Error>)] {
        await withTaskGroup(of: (UUID, Result<SalesPage, Error>).self) { group in
            for job in jobs {
                group.addTask {
                    guard let client = job.client else { return (job.id, .failure(CancellationError())) }
                    do {
                        return (job.id, .success(try await SalesFetcher.fetch(
                            client: client, accountLabel: job.label, since: since, knownProducts: job.known)))
                    } catch {
                        return (job.id, .failure(error))
                    }
                }
            }
            var out: [(UUID, Result<SalesPage, Error>)] = []
            for await r in group { out.append(r) }
            return out
        }
    }

    private static func salesMessage(for error: Error) -> String {
        if case let StripeError.http(status, _) = error, status == 401 || status == 403 {
            return "Your Stripe key can't read sales yet. In Stripe, edit the key and set Charges, Customers, Invoices and Products to Read."
        }
        return "Couldn't load sales: \(error.localizedDescription)"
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
            case .notRestricted: "Use a restricted key (starts with rk_live_ or rk_test_) with read access to Balance, Subscriptions, Charges, Customers, Invoices and Products. Full secret keys (sk_) aren't accepted."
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
        if var entry = salesPages[id] {
            for i in entry.page.sales.indices { entry.page.sales[i].accountLabel = label }
            salesPages[id] = entry
        }
        accountStore.save(accounts)
        publishSales()
    }

    func removeAccount(_ id: UUID) {
        try? keychain.delete(account: id)
        keyCache[id] = nil
        accounts.removeAll { $0.id == id }
        if prefs.accountFilter == id { prefs.accountFilter = nil }
        readings[id] = nil
        salesPages[id] = nil
        salesErrors[id] = nil
        accountStore.save(accounts)
        publishSales()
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

enum AppScreen: Equatable {
    case desk
    case settings(SettingsTab)
    case summary
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case accounts, sales, goals, desk
    var id: String { rawValue }
    var title: String {
        switch self {
        case .accounts: "Accounts"
        case .sales: "Sales"
        case .goals: "Goals"
        case .desk: "Desk"
        }
    }
    var symbol: String {
        switch self {
        case .accounts: "person.2.fill"
        case .sales: "banknote.fill"
        case .goals: "flag.checkered"
        case .desk: "rectangle.3.group.fill"
        }
    }
}
