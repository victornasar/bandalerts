import BandalertsCore
import SwiftUI

/// Menu bar text: today's net across all accounts. Never shows 0 for an error.
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let s = model.summary
        if model.accounts.isEmpty {
            Image("MenuBarIcon")
        } else if let total = s.formattedTotal {
            if s.totalIsStale || s.totalIsIncomplete {
                Text("\(Image(systemName: "exclamationmark.circle")) \(total)")
            } else {
                Text("\(Image("MenuBarIcon")) \(total)")
            }
        } else {
            Text("\(Image("MenuBarIcon")) —")
        }
    }
}

/// Shared list of accounts, total and MRR. Used by the panel and the menu bar popover.
struct RevenueSummaryView: View {
    @Environment(AppModel.self) private var model
    var compact = false

    var body: some View {
        let s = model.summary
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                StatusLine()
            }

            VStack(spacing: 4) {
                ForEach(s.rows) { row in
                    AccountRowView(row: row)
                }
            }

            Divider()

            HStack(alignment: .firstTextBaseline) {
                Text("Total").font(.headline)
                if s.totalIsIncomplete {
                    Badge(symbol: "exclamationmark.triangle.fill", help: "Some accounts have no number for today, so they're left out of the total.")
                } else if s.totalIsStale {
                    Badge(symbol: "clock.badge.exclamationmark", help: "Includes a cached value from a refresh that failed.")
                }
                Spacer()
                Text(s.formattedTotal ?? "—")
                    .font(.system(compact ? .title3 : .title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }

            HStack(alignment: .firstTextBaseline) {
                Text("MRR")
                    .foregroundStyle(.secondary)
                Text("approx.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                if s.mrrIsStale || s.mrrIsIncomplete {
                    Badge(symbol: "clock.badge.exclamationmark",
                          help: s.mrrIsIncomplete ? "Some accounts have no MRR yet." : "Includes a cached value from a refresh that failed.")
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(s.formattedMRR ?? "—").monospacedDigit()
                    ForEach(s.mrrOtherCurrencies) { line in
                        Text(line.formatted)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .help("Priced in \(line.currency.uppercased()); not added to MRR")
                    }
                }
            }
            .help("Active subscriptions only, price × quantity per month. Coupons and discounts are ignored." +
                  (s.mrrSkippedItems > 0 ? " \(s.mrrSkippedItems) metered or tiered item(s) left out." : ""))
        }
    }
}

struct AccountRowView: View {
    let row: AccountRow

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(row.label)
                .lineLimit(1)
                .truncationMode(.tail)
            if row.isStale {
                Badge(symbol: "clock.badge.exclamationmark",
                      help: "Last refresh failed: \(row.error ?? "unknown error")" + (row.hasValue ? "\nShowing the last good value." : ""))
            }
            Spacer(minLength: 8)
            if row.hasValue {
                VStack(alignment: .trailing, spacing: 1) {
                    ForEach(row.lines) { line in
                        Text(line.formatted)
                            .monospacedDigit()
                            .foregroundStyle(line.countsTowardTotal ? .primary : .secondary)
                            .help(line.countsTowardTotal ? "" : "Settles in \(line.currency.uppercased()); not included in the total")
                    }
                }
            } else {
                Text(row.error == nil ? "…" : "—")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
    }
}

struct Badge: View {
    let symbol: String
    let help: String

    var body: some View {
        Image(systemName: symbol)
            .font(.caption2)
            .foregroundStyle(.orange)
            .help(help)
            .accessibilityLabel(help)
    }
}

struct StatusLine: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.isPaused {
                Text("Paused")
            } else if let updated = model.lastUpdated {
                Text(updated, format: .dateTime.hour().minute())
            } else if model.isRefreshing {
                Text("Loading…")
            }
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .monospacedDigit()
    }
}

/// Content of the floating panel.
struct PanelView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.accounts.isEmpty {
                VStack(spacing: 10) {
                    Image("Logomark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                    Text("No Stripe accounts yet")
                        .font(.headline)
                    Button("Add a Stripe key…") {
                        model.showSettings()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    RevenueSummaryView()
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 12)
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.regularMaterial)
        .ignoresSafeArea()
    }
}

/// Content of the menu bar popover.
struct MenuContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.accounts.isEmpty {
                Text("Add a restricted Stripe key to get started.")
                    .foregroundStyle(.secondary)
            } else {
                RevenueSummaryView(compact: true)
            }

            Divider()

            Toggle("Extra floating window (not the widget)", isOn: Binding(get: { model.panelVisible }, set: { _ in model.togglePanel() }))
            Text("For the desktop, add the Band Alerts widget: right-click the desktop → Edit Widgets.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack {
                Button("Refresh") { model.refreshNow() }
                    .disabled(model.isPaused || model.accounts.isEmpty)
                Spacer()
                Button("Settings…") {
                    model.showSettings()
                }
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
    }
}
