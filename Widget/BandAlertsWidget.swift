import BandalertsCore
import SwiftUI
import WidgetKit

struct RevenueEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Reads whatever the menu bar app last wrote. The widget never talks to Stripe and never sees keys.
struct RevenueProvider: TimelineProvider {
    func placeholder(in context: Context) -> RevenueEntry {
        RevenueEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (RevenueEntry) -> Void) {
        completion(RevenueEntry(date: .now, snapshot: Self.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RevenueEntry>) -> Void) {
        let now = Date()
        let snapshot = Self.load()
        var entries = [RevenueEntry(date: now, snapshot: snapshot)]
        // At LA midnight the net numbers stop being "today's": redraw then, even if the app is asleep.
        if let snapshot, snapshot.dayEnd > now {
            entries.append(RevenueEntry(date: snapshot.dayEnd, snapshot: snapshot))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
    }

    static func load() -> WidgetSnapshot? {
        SharedStore.url().flatMap(SharedStore.read(from:))
    }
}

@main
struct BandAlertsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BandAlertsRevenue", provider: RevenueProvider()) { entry in
            RevenueWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Band Alerts")
        .description("Today's Stripe net volume across your accounts, and approximate MRR.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct RevenueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: RevenueEntry

    private var snap: WidgetSnapshot? { entry.snapshot }
    /// False after LA midnight until the app writes the new day's numbers.
    private var isToday: Bool { snap?.isForToday(at: entry.date) ?? false }

    var body: some View {
        if let snap, snap.rows.isEmpty {
            message("Add a Stripe key in Band Alerts (menu bar → Settings).")
        } else if let snap {
            switch family {
            case .systemSmall: small(snap)
            default: wide(snap)
            }
        } else {
            // Nothing readable in the shared container: the app hasn't run yet, or the
            // widget isn't allowed to read the App Group (a signing problem).
            message("No data from Band Alerts yet. Make sure the app is running.")
        }
    }

    private func message(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Spacer(minLength: 0)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image("LogomarkSmall")
                .resizable()
                .scaledToFit()
                .frame(width: 12, height: 12)
                .foregroundStyle(Color(red: 1, green: 0x4D / 255.0, blue: 0))   // brand orange #FF4D00
                .widgetAccentable()
                .accessibilityHidden(true)
            Text("TODAY")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if let snap, isToday, snap.totalIsStale || snap.totalIsIncomplete {
                Image(systemName: snap.totalIsIncomplete ? "exclamationmark.triangle.fill" : "clock.badge.exclamationmark")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func totalText(_ snap: WidgetSnapshot, size: CGFloat) -> some View {
        Text(isToday ? (snap.formattedTotal ?? "—") : "—")
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .widgetAccentable()
            .contentTransition(.numericText())
    }

    private func mrrLine(_ snap: WidgetSnapshot) -> some View {
        HStack(spacing: 4) {
            Text("MRR ≈")
            Text(snap.formattedMRR ?? "—").monospacedDigit()
            if snap.mrrIsStale || snap.mrrIsIncomplete {
                Image(systemName: "clock.badge.exclamationmark").foregroundStyle(.orange)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func footer(_ snap: WidgetSnapshot) -> some View {
        Group {
            if isToday {
                Text("as of \(snap.generatedAt.formatted(date: .omitted, time: .shortened))")
            } else {
                Text("New day, waiting for update")
            }
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .lineLimit(1)
    }

    private func small(_ snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            Spacer(minLength: 0)
            totalText(snap, size: 30)
            mrrLine(snap)
            Spacer(minLength: 0)
            footer(snap)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func wide(_ snap: WidgetSnapshot) -> some View {
        let maxRows = family == .systemLarge ? 10 : 3
        return VStack(alignment: .leading, spacing: 6) {
            header
            HStack(alignment: .firstTextBaseline) {
                totalText(snap, size: family == .systemLarge ? 38 : 32)
                Spacer(minLength: 8)
                mrrLine(snap).fixedSize()
            }
            Divider()
            VStack(spacing: 3) {
                ForEach(Array(snap.rows.prefix(maxRows).enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(row.label).lineLimit(1)
                        if row.isStale {
                            Image(systemName: "clock.badge.exclamationmark").font(.caption2).foregroundStyle(.orange)
                        }
                        Spacer(minLength: 6)
                        if isToday, !row.lines.isEmpty {
                            Text(row.lines.map(\.formatted).joined(separator: " · "))
                                .monospacedDigit()
                                .foregroundStyle(row.lines.allSatisfy(\.countsTowardTotal) ? .primary : .secondary)
                                .lineLimit(1)
                        } else {
                            Text("—").foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                }
                if snap.rows.count > maxRows {
                    Text("+\(snap.rows.count - maxRows) more")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
            footer(snap)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
