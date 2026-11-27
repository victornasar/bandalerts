import Foundation

public struct CurrencyLine: Sendable, Equatable, Identifiable {
    public var currency: String
    public var minorUnits: Int64
    public var countsTowardTotal: Bool
    public var id: String { currency }
    public var formatted: String { Money.format(minorUnits, currency: currency) }
}

public struct AccountRow: Sendable, Equatable, Identifiable {
    public var id: UUID
    public var label: String
    /// Empty when there is no value for today (never fetched, or only yesterday's value).
    public var lines: [CurrencyLine]
    public var isStale: Bool
    public var error: String?
    /// When today's value was fetched; nil when there is none.
    public var fetchedAt: Date?
    public var hasValue: Bool { !lines.isEmpty }
}

public struct Summary: Sendable, Equatable {
    public var rows: [AccountRow]
    /// Sum of every account's total-currency line. nil when no account has a value for today.
    public var total: Int64?
    /// Some contributing value is a cached one from a failed refresh.
    public var totalIsStale: Bool
    /// At least one account has no value for today, so `total` leaves it out.
    public var totalIsIncomplete: Bool
    /// The oldest fetch behind `total`, so the total is "as of" this time. nil when there is no total.
    public var totalAsOf: Date?
    /// Net volume on the same weekday last week up to the same clock time, in the total currency.
    /// nil unless every account has both today's value and last week's, and none is stale:
    /// a partial comparison would mislead.
    public var lastWeekByNow: Int64?
    /// The moment last week that `lastWeekByNow` runs up to.
    public var lastWeekCutoff: Date?

    /// MRR in the total currency, nil if no account has an MRR value yet.
    public var mrr: Int64?
    /// MRR priced in other currencies, kept out of `mrr`.
    public var mrrOtherCurrencies: [CurrencyLine]
    public var mrrIsStale: Bool
    public var mrrIsIncomplete: Bool
    public var mrrSkippedItems: Int

    public let totalCurrency: String

    public var formattedTotal: String? { total.map { Money.format($0, currency: totalCurrency) } }
    public var formattedMRR: String? { mrr.map { Money.format($0, currency: totalCurrency) } }

    public static func make(_ readings: [AccountReading], now: Date,
                            totalCurrency: String = "usd",
                            timeZone: TimeZone = DayWindow.losAngeles) -> Summary {
        var rows: [AccountRow] = []
        var total: Int64?
        var totalStale = false
        var incomplete = false
        var asOf: Date?
        let cutoff = Baseline.cutoff(for: now, in: timeZone)
        var lastWeek: Int64 = 0
        var lastWeekMissing = false

        var mrr: Int64?
        var mrrOther: [String: Int64] = [:]
        var mrrStale = false
        var mrrIncomplete = false
        var skipped = 0

        for reading in readings {
            let todays = reading.todaysNet(now: now, timeZone: timeZone)
            var lines: [CurrencyLine] = []
            if let todays {
                if let day = reading.baseline(for: now, timeZone: timeZone) {
                    lastWeek += day.total(upTo: cutoff, currency: totalCurrency)
                } else {
                    lastWeekMissing = true
                }
                lines = todays.lines
                    .map { CurrencyLine(currency: $0.key, minorUnits: $0.value, countsTowardTotal: $0.key == totalCurrency) }
                    .sorted { ($0.countsTowardTotal ? 0 : 1, $0.currency) < ($1.countsTowardTotal ? 0 : 1, $1.currency) }
                if let amount = todays.lines[totalCurrency] {
                    total = (total ?? 0) + amount
                    if reading.net.isStale { totalStale = true }
                    asOf = min(asOf ?? todays.fetchedAt, todays.fetchedAt)
                }
            } else {
                incomplete = true
            }
            rows.append(AccountRow(id: reading.id, label: reading.label, lines: lines,
                                   isStale: reading.net.isStale, error: reading.net.lastError,
                                   fetchedAt: todays?.fetchedAt))

            if let snap = reading.mrr.lastGood {
                for (currency, amount) in snap.result.byCurrency {
                    if currency == totalCurrency { mrr = (mrr ?? 0) + amount } else { mrrOther[currency, default: 0] += amount }
                }
                if snap.result.byCurrency.isEmpty { mrr = mrr ?? 0 }
                skipped += snap.result.skippedItems
                if reading.mrr.isStale { mrrStale = true }
            } else {
                mrrIncomplete = true
            }
        }

        let other = mrrOther
            .map { CurrencyLine(currency: $0.key, minorUnits: $0.value, countsTowardTotal: false) }
            .sorted { $0.currency < $1.currency }

        let comparable = total != nil && !incomplete && !totalStale && !lastWeekMissing
        return Summary(rows: rows, total: total, totalIsStale: totalStale, totalIsIncomplete: incomplete && total != nil,
                       totalAsOf: asOf,
                       lastWeekByNow: comparable ? lastWeek : nil,
                       lastWeekCutoff: comparable ? cutoff : nil,
                       mrr: mrr, mrrOtherCurrencies: other, mrrIsStale: mrrStale,
                       mrrIsIncomplete: mrrIncomplete && mrr != nil, mrrSkippedItems: skipped,
                       totalCurrency: totalCurrency)
    }
}

/// A value that hasn't been refreshed for a while is stale even if no fetch failed: the poll
/// loop may have stopped, or a request may be hanging.
public enum Freshness {
    /// True when `fetchedAt` is more than `maxAge` seconds before `date`. No value is never "outdated".
    public static func isOutdated(_ fetchedAt: Date?, at date: Date, maxAge: TimeInterval) -> Bool {
        guard let fetchedAt else { return false }
        return date.timeIntervalSince(fetchedAt) > maxAge
    }
}
