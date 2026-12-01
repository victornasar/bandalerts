import BandalertsCore
import SwiftUI

// The desk widgets. Every colour, size and space comes from DS (DesignSystem.swift).

private typealias P = DS.Palette
private typealias T = DS.Typography

/// Our logomark, as drawn by the brand asset (never redrawn in code).
struct Logomark: View {
    var size: CGFloat
    var body: some View {
        Image(nsImage: BrandImages.logomark())
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A widget's top line: the logomark, then what the widget is.
struct WidgetHeader<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: DS.Space.tight + 1) {
            Logomark(size: 12)
            Text(title).lineLimit(1)
            Spacer(minLength: DS.Space.tight)
            trailing
        }
        .font(T.label)
        .foregroundStyle(P.textMuted)
    }
}

extension WidgetHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// The solid body every desk widget sits on.
struct DeskCard<Content: View>: View {
    var size: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(DS.Space.inset)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(P.surface, in: .rect(cornerRadius: DS.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(P.border, lineWidth: DS.hairline))
            .elevation(DS.Elevation.card)
            .contentShape(.rect(cornerRadius: DS.Radius.card, style: .continuous))
    }
}

/// Today: the total, MRR, and one brand-orange band per sale.
struct TodayWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        if let snap = snapshot, !snap.rows.isEmpty {
            let today = snap.isForToday(at: date)
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(title: header(snap, today: today))
                HStack(alignment: .bottom, spacing: DS.Space.related) {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: 0)
                        Text(today ? (snap.total.map { Money.formatShort($0, currency: snap.totalCurrency) } ?? "—") : "—")
                            .font(T.display)
                            .monospacedDigit()
                            .foregroundStyle(P.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                            .contentTransition(.numericText())
                        Text("MRR " + (snap.mrr.map { Money.formatShort($0, currency: snap.totalCurrency) } ?? "—"))
                            .font(T.metric)
                            .monospacedDigit()
                            .foregroundStyle(P.textMuted)
                            .lineLimit(1)
                            .padding(.top, 1)
                        if today, !snap.isTotalStale(at: date, maxAge: AppModel.maxDataAge),
                           let lastWeek = snap.lastWeekByNow, let cutoff = snap.lastWeekCutoff {
                            Text(ComparisonText.title(cutoff) + ": " + Money.formatShort(lastWeek, currency: snap.totalCurrency))
                                .font(T.caption)
                                .monospacedDigit()
                                .foregroundStyle(P.textMuted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.top, 2)
                        }
                        Spacer(minLength: 0)
                        StatusText(snap: snap, today: today, date: date)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    BandStackView(count: today ? snap.salesCount : 0)
                        .frame(width: 30)
                        .padding(.top, DS.Space.related)
                }
            }
        } else {
            EmptyStateView()
        }
    }

    private func header(_ snap: WidgetSnapshot, today: Bool) -> String {
        guard today, snap.salesError == nil || snap.salesCount > 0 else { return "Today" }
        let n = snap.salesCount
        if n == 0 { return "Today · no sales" }
        return "Today · \(snap.salesHaveMore ? "\(n)+" : "\(n)") \(n == 1 ? "sale" : "sales")"
    }
}

/// Latest Sales: the newest few (three, or six when Large).
struct SalesWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    var maxRows = 3

    var body: some View {
        if let snap = snapshot, !snap.rows.isEmpty {
            let sales = snap.isForToday(at: date) ? Array(snap.latestSales.prefix(maxRows)) : []
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(title: "Latest sales") {
                    if let last = sales.first {
                        Text(last.created, format: .dateTime.hour().minute()).foregroundStyle(P.textFaint)
                    }
                }
                .padding(.bottom, DS.Space.related)

                if sales.isEmpty {
                    Spacer(minLength: 0)
                    if let error = snap.salesError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(T.body)
                            .foregroundStyle(P.warning)
                            .lineLimit(3)
                    } else {
                        Text("No sales yet today. Each one will slide in from the top of the screen.")
                            .font(T.body)
                            .foregroundStyle(P.textMuted)
                            .lineLimit(3)
                    }
                    Spacer(minLength: 0)
                } else {
                    VStack(spacing: DS.Space.related) {
                        ForEach(sales) { sale in
                            SaleRowView(sale: sale, showAccount: snap.multipleAccounts)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            EmptyStateView()
        }
    }
}

struct SaleRowView: View {
    let sale: Sale
    var showAccount: Bool

    var body: some View {
        HStack(spacing: DS.Space.item) {
            RoundedRectangle(cornerRadius: DS.Radius.mark)
                .fill(sale.kind == .renewal ? P.renewal : P.brand)
                .frame(width: 4, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(SaleText.who(sale)).font(T.title).foregroundStyle(P.text)
                Text(SaleText.what(sale, showAccount: showAccount)).font(T.small).foregroundStyle(P.textMuted)
            }
            .lineLimit(1)
            Spacer(minLength: DS.Space.related)
            Text(Money.formatShort(sale.amount, currency: sale.currency))
                .font(T.amount)
                .monospacedDigit()
                .foregroundStyle(sale.kind == .renewal ? P.textMuted : P.text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Accounts: each account's net today, in the order set in Settings, and the total.
struct AccountsWidgetView: View {
    let snapshot: WidgetSnapshot?
    let date: Date
    var maxRows = 4

    var body: some View {
        if let snap = snapshot, !snap.rows.isEmpty {
            let today = snap.isForToday(at: date)
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(title: "Accounts")
                    .padding(.bottom, DS.Space.related)
                VStack(spacing: DS.Space.related - 2) {
                    ForEach(Array(snap.rows.prefix(maxRows).enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.related - 2) {
                            Text(row.label).font(T.title).foregroundStyle(P.text)
                            if row.isStale(at: date, maxAge: AppModel.maxDataAge) {
                                Text("couldn't refresh").font(T.small).foregroundStyle(P.warning)
                            }
                            Spacer(minLength: DS.Space.related)
                            Text(today && !row.lines.isEmpty ? row.lines.map(\.formatted).joined(separator: " + ") : "—")
                                .font(T.amount)
                                .monospacedDigit()
                                .foregroundStyle(row.lines.allSatisfy(\.countsTowardTotal) ? P.text : P.textMuted)
                        }
                        .lineLimit(1)
                    }
                }
                if snap.rows.count > maxRows {
                    Text("+\(snap.rows.count - maxRows) more").font(T.small).foregroundStyle(P.textFaint).padding(.top, DS.Space.tight)
                }
                Spacer(minLength: 0)
                Rectangle().fill(P.border).frame(height: DS.hairline * 2)
                HStack(alignment: .firstTextBaseline) {
                    Text("Total").font(T.label).foregroundStyle(P.textMuted)
                    Spacer()
                    Text(today ? (snap.formattedTotal ?? "—") : "—")
                        .font(T.amountStrong)
                        .monospacedDigit()
                        .foregroundStyle(P.text)
                }
                .padding(.top, DS.Space.related - 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            EmptyStateView()
        }
    }
}

/// Goals: progress toward the next MRR milestone, and today's revenue goal when one is set.
struct GoalWidgetView: View {
    let mrr: Goals.Progress?
    let daily: Goals.Progress?
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "Goals")
                .padding(.bottom, DS.Space.item)
            if let mrr {
                GoalBar(label: "MRR", progress: mrr, currency: currency)
            } else {
                Text("MRR appears after the first refresh.").font(T.body).foregroundStyle(P.textMuted)
            }
            Spacer(minLength: DS.Space.related)
            if let daily {
                GoalBar(label: "Today", progress: daily, currency: currency)
            } else {
                Text("Set a daily revenue goal in Settings → Goals.").font(T.small).foregroundStyle(P.textFaint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct GoalBar: View {
    let label: String
    let progress: Goals.Progress
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(T.label).foregroundStyle(P.textMuted)
                Spacer()
                Text(Money.formatShort(progress.current, currency: currency))
                    .font(T.amount).foregroundStyle(P.text)
                Text("of " + Money.formatShort(progress.target, currency: currency))
                    .font(T.small).foregroundStyle(P.textMuted)
            }
            .monospacedDigit()
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(P.border)
                    Capsule().fill(P.brand)
                        .frame(width: max(geo.size.width * progress.fraction, progress.current > 0 ? 6 : 0))
                }
            }
            .frame(height: 6)
            .animation(DS.Motion.band, value: progress.fraction)
            Text(progress.isReached
                 ? "Reached"
                 : "\(Int((progress.fraction * 100).rounded(.down)))% · \(Money.formatShort(progress.remaining, currency: currency)) to go")
                .font(T.caption)
                .foregroundStyle(progress.isReached ? P.brandLight : P.textFaint)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The signature data graphic: one brand-orange band per sale today, stacked from the bottom,
/// newest on top. No sales shows three empty outlines.
struct BandStackView: View {
    var count: Int
    static let visibleMax = 11
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 3) {
            if count == 0 {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: DS.Radius.mark).strokeBorder(P.border, lineWidth: 1).frame(height: 6)
                }
            } else {
                ForEach((0..<min(count, Self.visibleMax)).reversed(), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: DS.Radius.mark).fill(P.brand).frame(height: 6)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? .default : DS.Motion.band, value: count)
        .accessibilityLabel("\(count) sales today")
    }
}

/// The comparison with the same weekday last week. Neutral words, never a coloured "+%".
enum ComparisonText {
    /// "Last Thu by now", with the weekday of the LA day it compares with.
    static func title(_ cutoff: Date) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.timeZone = DayWindow.losAngeles
        return "Last \(cutoff.formatted(style)) by now"
    }
}

struct StatusText: View {
    let snap: WidgetSnapshot
    let today: Bool
    let date: Date

    var body: some View {
        Group {
            if !today {
                Text("New day, waiting for update")
            } else if snap.totalIsIncomplete {
                Text("Some accounts missing").foregroundStyle(P.warning)
            } else if snap.isTotalStale(at: date, maxAge: AppModel.maxDataAge) {
                // The time of the last good data, not of the failed attempt.
                Text("Couldn't refresh · \((snap.totalAsOf ?? snap.generatedAt).formatted(date: .omitted, time: .shortened))")
                    .foregroundStyle(P.warning)
            } else {
                Text(snap.totalAsOf ?? snap.generatedAt, format: .dateTime.hour().minute())
            }
        }
        .font(T.caption)
        .foregroundStyle(P.textFaint)
        .lineLimit(1)
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.related) {
            Logomark(size: 26)
            Spacer(minLength: 0)
            Text("Waiting for the first refresh…")
                .font(T.bodyMedium)
                .foregroundStyle(P.textMuted)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The words on a sale, shared by the widgets, the sale card and the menu.
enum SaleText {
    /// "Sarah · Austin" (or "Sarah · Austin, US" with `fullPlace`), or whatever part is known.
    static func who(_ s: Sale, fullPlace: Bool = false) -> String {
        let place = fullPlace ? s.place : s.place?.split(separator: ",").first.map(String.init)
        let parts = [s.customerFirstName, place].compactMap { $0 }
        return parts.isEmpty ? "New sale" : parts.joined(separator: " · ")
    }

    /// "Renewal · Pro monthly · Main product"
    static func what(_ s: Sale, showAccount: Bool) -> String {
        let parts = [s.kind == .renewal ? "Renewal" : nil, s.plan, showAccount ? s.accountLabel : nil].compactMap { $0 }
        return parts.isEmpty ? s.accountLabel : parts.joined(separator: " · ")
    }
}
