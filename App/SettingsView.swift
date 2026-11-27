import AppKit
import BandalertsCore
import SwiftUI

private typealias P = DS.Palette
private typealias T = DS.Typography

// MARK: Dialog

/// Settings as a dialog over the desk: the desk blurs and dims behind a centred panel with a
/// searchable section list on the left and grouped rows on the right. Esc, ✕ or a click outside closes it.
struct SettingsDialog: View {
    @Environment(AppModel.self) private var model
    let tab: SettingsTab
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack {
            P.ground.opacity(0.55)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { model.showDesk() }

            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(P.border).frame(width: DS.hairline)
                VStack(spacing: 0) {
                    header
                    Rectangle().fill(P.border).frame(height: DS.hairline)
                    ScrollView {
                        Group {
                            switch tab {
                            case .accounts: AccountsSettingsView()
                            case .sales: SalesSettingsView()
                            case .goals: GoalsSettingsView()
                            case .desk: DeskSettingsView()
                            }
                        }
                        .frame(maxWidth: 600)
                        .padding(.horizontal, DS.Space.group)
                        .padding(.vertical, DS.Space.group + 4)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.automatic)
                }
                .background(P.ground)
            }
            .frame(maxWidth: 980, maxHeight: 680)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(P.border, lineWidth: DS.hairline))
            .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
            .padding(.horizontal, DS.Space.desk)
            .padding(.top, DeskMenuBar.height + DS.Space.group)
            .padding(.bottom, DS.Space.group)
        }
        .tint(P.action)
        .onExitCommand { model.showDesk() }
    }

    // Left: search, then the sections.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: DS.Space.related) {
                Image(systemName: "magnifyingglass").foregroundStyle(P.textMuted)
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .font(T.menu)
                    .focused($searchFocused)
            }
            .padding(.horizontal, DS.Space.item)
            .frame(height: 32)
            .background(P.raised, in: .rect(cornerRadius: 8, style: .continuous))
            .padding(.bottom, DS.Space.related)

            ForEach(visibleTabs) { item in
                Button { model.showSettings(item) } label: {
                    HStack(spacing: DS.Space.item) {
                        Image(systemName: item.symbol)
                            .frame(width: 18)
                            .foregroundStyle(item == tab ? P.onAction : P.textMuted)
                        Text(item.title)
                            .foregroundStyle(item == tab ? P.onAction : P.text)
                        Spacer()
                    }
                    .font(T.menu)
                    .padding(.horizontal, DS.Space.item)
                    .frame(height: 32)
                    .background(item == tab ? P.action : .clear, in: .rect(cornerRadius: 8, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if visibleTabs.isEmpty {
                Text("No matches").font(T.body).foregroundStyle(P.textMuted).padding(DS.Space.item)
            }
            Spacer()
            HStack(spacing: DS.Space.related) {
                Logomark(size: 14)
                Text("Band Alerts \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(T.small)
                    .foregroundStyle(P.textFaint)
            }
            .padding(.horizontal, DS.Space.item)
        }
        .padding(DS.Space.item)
        .frame(width: 240)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(P.surface)
    }

    private var header: some View {
        HStack(spacing: DS.Space.related) {
            Text("Settings").foregroundStyle(P.textMuted)
            Text("/").foregroundStyle(P.textFaint)
            Text(tab.title).foregroundStyle(P.text)
            Spacer()
            Button { model.showDesk() } label: {
                Image(systemName: "xmark").font(T.label).foregroundStyle(P.textMuted).frame(width: 24, height: 24).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Close (Esc)")
            .keyboardShortcut(.cancelAction)
        }
        .font(T.menu)
        .padding(.horizontal, DS.Space.group)
        .frame(height: 48)
    }

    /// Sections whose name or contents match the search.
    private var visibleTabs: [SettingsTab] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return SettingsTab.allCases }
        return SettingsTab.allCases.filter { ($0.title + " " + $0.keywords).lowercased().contains(q) }
    }
}

extension SettingsTab {
    var keywords: String {
        switch self {
        case .accounts: "stripe key restricted keychain add remove rename test"
        case .sales: "sound sample card notification permissions"
        case .goals: "goal milestone mrr daily target evening summary time"
        case .desk: "background wallpaper widgets layout reset size compact large today latest sales accounts"
        }
    }
}

// MARK: Building blocks (match T3 Code's settings: titled groups of rows)

/// A titled group of rows in a rounded card.
struct SettingsGroup<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.item) {
            Text(title).font(T.heading).foregroundStyle(P.text)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { Rectangle().fill(P.border).frame(height: DS.hairline) }
                        row
                    }
                }
            }
            .background(P.surface, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(P.border, lineWidth: DS.hairline))
            if let footer {
                Text(footer).font(T.small).foregroundStyle(P.textMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, DS.Space.group + 4)
    }
}

/// One setting: title and description on the left, its control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.inset) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(T.title).foregroundStyle(P.text)
                if let detail {
                    Text(detail).font(T.small).foregroundStyle(P.textMuted).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.Space.inset)
            control
        }
        .padding(.horizontal, DS.Space.inset)
        .padding(.vertical, DS.Space.item + 2)
    }
}

// MARK: Accounts

struct AccountsSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newLabel = ""
    @State private var newKey = ""
    @State private var isAdding = false
    @State private var addError: String?
    @State private var pendingRemoval: Account?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: "Stripe accounts",
                          footer: "Rename an account by editing its name. Removing one deletes its key from your Keychain; the key stays valid in Stripe until you revoke it there.") {
                if model.accounts.isEmpty {
                    SettingsRow(title: "No accounts yet", detail: "Add a restricted key below to start counting.") { EmptyView() }
                }
                ForEach(model.accounts) { account in
                    AccountSettingsRow(account: account) { pendingRemoval = account }
                }
            }

            SettingsGroup(title: "Add account",
                          footer: "In Stripe: Developers → API keys → Create restricted key → Custom permissions. Set Balance, Subscriptions, Charges, Customers, Invoices and Products to Read and leave the rest as None. The last four are only for sale cards. The key is checked against Stripe, then stored only in your Keychain.") {
                SettingsRow(title: "Name", detail: "How this account appears on the desk.") {
                    TextField("", text: $newLabel, prompt: Text("e.g. Main product"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }
                SettingsRow(title: "Restricted key", detail: "Starts with rk_live_ or rk_test_.") {
                    SecureField("", text: $newKey, prompt: Text("rk_live_…"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }
                if let addError {
                    SettingsRow(title: "Couldn't add the key", detail: addError) {
                        Image(systemName: "xmark.octagon.fill").foregroundStyle(P.danger)
                    }
                }
                SettingsRow(title: "Check and save", detail: "Nothing is saved if Stripe rejects the key.") {
                    HStack(spacing: DS.Space.related) {
                        if isAdding { ProgressView().controlSize(.small) }
                        Button("Check & Add") { add() }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .disabled(isAdding || newLabel.isEmpty || newKey.isEmpty)
                    }
                }
            }
        }
        .confirmationDialog(
            "Remove \(pendingRemoval?.label ?? "account")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { account in
            Button("Remove", role: .destructive) { model.removeAccount(account.id) }
        } message: { _ in
            Text("Its key is deleted from your Keychain. The key itself stays valid in Stripe until you revoke it there.")
        }
    }

    private func add() {
        isAdding = true
        addError = nil
        let label = newLabel, key = newKey
        Task {
            defer { isAdding = false }
            do {
                try await model.addAccount(label: label, key: key)
                newLabel = ""
                newKey = ""
            } catch {
                addError = Redact.secrets(in: error.localizedDescription)
            }
        }
    }
}

private struct AccountSettingsRow: View {
    @Environment(AppModel.self) private var model
    let account: Account
    let onRemove: () -> Void
    @State private var label = ""

    var body: some View {
        HStack(spacing: DS.Space.related) {
            TextField("Name", text: $label)
                .textFieldStyle(.plain)
                .font(T.title)
                .foregroundStyle(P.text)
                .onSubmit { model.rename(account.id, to: label) }
            if account.isTestMode {
                Text("TEST")
                    .font(T.label)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(P.warning.opacity(0.18), in: Capsule())
                    .foregroundStyle(P.warning)
            }
            if let error = model.readings[account.id]?.net.lastError {
                Label("Couldn't refresh", systemImage: "exclamationmark.triangle.fill")
                    .font(T.small)
                    .foregroundStyle(P.warning)
                    .help(error)
            }
            Spacer()
            Button("Remove", role: .destructive, action: onRemove)
        }
        .padding(.horizontal, DS.Space.inset)
        .padding(.vertical, DS.Space.item + 2)
        .onAppear { label = account.label }
    }
}

// MARK: Sales

struct SalesSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.prefs
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: "Sale card") {
                SettingsRow(title: "Play a sound",
                            detail: "A soft sound when a sale slides in.") {
                    Toggle("", isOn: $prefs.saleSound).toggleStyle(.switch).labelsHidden()
                }
                SettingsRow(title: "Preview",
                            detail: "Every new sale slides down from the top of the screen for five seconds, even when Band Alerts is in the background.") {
                    Button("Show Sample Sale") { model.showSampleSale() }
                }
            }
            SettingsGroup(title: "Status") {
                if let error = model.salesError {
                    SettingsRow(title: "Sales can't be read", detail: error) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(P.warning)
                    }
                } else {
                    SettingsRow(title: "Sales today",
                                detail: "Sales from before Band Alerts started never get a card.") {
                        Text(model.sales.isEmpty ? "None yet" : "\(model.sales.count)\(model.salesHaveMore ? "+" : "")")
                            .font(T.amount)
                            .monospacedDigit()
                            .foregroundStyle(P.text)
                    }
                }
            }
        }
    }
}

// MARK: Desk

struct DeskSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.prefs
        let layout = model.layout
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: "Appearance") {
                SettingsRow(title: "Background", detail: "Band Alerts' dark desk, or your Mac's own wallpaper.") {
                    Picker("", selection: $prefs.deskBackground) {
                        ForEach(Preferences.DeskBackground.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            SettingsGroup(title: "Widgets",
                          footer: "Drag a widget anywhere on the desk. Right-click one to remove it.") {
                ForEach(DeskWidgetKind.allCases) { kind in
                    SettingsRow(title: kind.title, detail: kind.detail) {
                        Picker("", selection: Binding(get: { layout.size(of: kind) }, set: { layout.setSize(kind, $0) })) {
                            ForEach(WidgetSize.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .disabled(layout.missing.contains(kind))
                        Toggle("", isOn: Binding(
                            get: { !layout.missing.contains(kind) },
                            set: { on in withAnimation(DS.Motion.standard) { on ? layout.add(kind) : layout.remove(kind) } }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                    }
                }
                SettingsRow(title: "Layout", detail: "Put every widget back where it started.") {
                    Button("Reset Layout") { withAnimation(DS.Motion.standard) { layout.reset() } }
                }
            }
        }
    }
}

extension DeskWidgetKind {
    var detail: String {
        switch self {
        case .today: "Today's total, MRR, and one band per sale."
        case .sales: "Your latest three sales."
        case .accounts: "Each account's net today, and the total."
        case .goal: "Progress to your next MRR milestone and today's goal."
        }
    }
}

// MARK: Goals

struct GoalsSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.prefs
        VStack(alignment: .leading, spacing: 0) {
            SettingsGroup(title: "MRR milestone",
                          footer: "Crossing a milestone slides in a card, once. Milestones you'd already passed when Band Alerts opened are never celebrated.") {
                SettingsRow(title: "Target", detail: "Follow $1k → $5k → $10k → $25k…, or set your own.") {
                    Picker("", selection: Binding(get: { prefs.mrrGoal == nil ? 0 : 1 },
                                                  set: { prefs.mrrGoal = $0 == 0 ? nil : (prefs.mrrGoal ?? model.mrrGoal?.target ?? 100_000) })) {
                        Text("Next milestone").tag(0)
                        Text("Custom").tag(1)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                if prefs.mrrGoal != nil {
                    SettingsRow(title: "Custom MRR goal", detail: "In US dollars.") {
                        DollarField(value: $prefs.mrrGoal)
                    }
                }
                if let g = model.mrrGoal {
                    SettingsRow(title: "Progress", detail: g.isReached ? "Reached." : "\(Money.formatShort(g.remaining, currency: "usd")) to go.") {
                        Text("\(Int((g.fraction * 100).rounded(.down)))%").font(DS.Typography.amount).foregroundStyle(DS.Palette.text)
                    }
                }
            }
            SettingsGroup(title: "Daily goal") {
                SettingsRow(title: "Daily revenue goal", detail: "Today's net volume across your accounts. A card slides in when you reach it.") {
                    Toggle("", isOn: Binding(get: { prefs.dailyGoal != nil },
                                             set: { prefs.dailyGoal = $0 ? (prefs.dailyGoal ?? 100_000) : nil }))
                        .toggleStyle(.switch).labelsHidden()
                }
                if prefs.dailyGoal != nil {
                    SettingsRow(title: "Amount", detail: "In US dollars.") {
                        DollarField(value: $prefs.dailyGoal)
                    }
                }
            }
            SettingsGroup(title: "Evening summary",
                          footer: "Revenue, number of sales, best account, top country, and how far you are from your goals. Click the card to see it in full.") {
                SettingsRow(title: "Summarise my day", detail: "A card slides in once a day at this time.") {
                    Toggle("", isOn: $prefs.summaryEnabled).toggleStyle(.switch).labelsHidden()
                }
                if prefs.summaryEnabled {
                    SettingsRow(title: "Time", detail: "Your Mac's local time.") {
                        DatePicker("", selection: Binding(
                            get: { Calendar.current.date(bySettingHour: prefs.summaryMinutes / 60, minute: prefs.summaryMinutes % 60, second: 0, of: .now) ?? .now },
                            set: {
                                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                                prefs.summaryMinutes = (c.hour ?? 20) * 60 + (c.minute ?? 0)
                                prefs.summaryLastShown = nil
                            }), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    }
                }
                SettingsRow(title: "Today's summary", detail: "Open it now.") {
                    Button("Show Summary") { model.showSummary() }
                }
            }
        }
    }
}

/// A whole-dollar amount field bound to minor units.
struct DollarField: View {
    @Binding var value: Int64?

    var body: some View {
        TextField("", value: Binding(get: { Int((value ?? 0) / 100) }, set: { value = max(Int64($0), 1) * 100 }),
                  format: .currency(code: "USD").precision(.fractionLength(0)))
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 140)
    }
}
