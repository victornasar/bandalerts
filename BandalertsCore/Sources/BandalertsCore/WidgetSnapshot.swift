import Foundation

/// Everything a desk widget shows, in one value: display numbers and the latest few sales.
/// Built from the model on every redraw; never written to disk.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public struct Line: Codable, Sendable, Equatable {
        public var currency: String
        public var minorUnits: Int64
        public var countsTowardTotal: Bool
        public var formatted: String { Money.format(minorUnits, currency: currency) }
    }

    public struct Row: Codable, Sendable, Equatable {
        public var label: String
        public var lines: [Line]
        public var isStale: Bool
        public var fetchedAt: Date?

        /// Failed to refresh, or not refreshed for longer than `maxAge`.
        public func isStale(at date: Date, maxAge: TimeInterval) -> Bool {
            isStale || Freshness.isOutdated(fetchedAt, at: date, maxAge: maxAge)
        }
    }

    /// The LA day the net numbers belong to.
    public var dayStart: Date
    public var dayEnd: Date
    public var generatedAt: Date
    public var rows: [Row]
    public var totalCurrency: String
    public var total: Int64?
    public var totalIsStale: Bool
    public var totalIsIncomplete: Bool
    /// The oldest fetch behind `total`.
    public var totalAsOf: Date?
    /// See `Summary.lastWeekByNow`.
    public var lastWeekByNow: Int64?
    public var lastWeekCutoff: Date?
    public var mrr: Int64?
    public var mrrIsStale: Bool
    public var mrrIsIncomplete: Bool
    /// Today's sale count (a lower bound when `salesHaveMore`), for the band stack.
    public var salesCount: Int
    public var salesHaveMore: Bool
    /// The newest sales (up to eight), newest first.
    public var latestSales: [Sale]
    /// Why sales can't be shown, if they can't.
    public var salesError: String?
    public var multipleAccounts: Bool

    public init(summary: Summary, sales: [Sale] = [], salesHaveMore: Bool = false, salesError: String? = nil,
                now: Date, timeZone: TimeZone = DayWindow.losAngeles) {
        let day = DayWindow.containing(now, in: timeZone)
        dayStart = day.start
        dayEnd = day.end
        generatedAt = now
        rows = summary.rows.map { row in
            Row(label: row.label,
                lines: row.lines.map { Line(currency: $0.currency, minorUnits: $0.minorUnits, countsTowardTotal: $0.countsTowardTotal) },
                isStale: row.isStale, fetchedAt: row.fetchedAt)
        }
        totalCurrency = summary.totalCurrency
        total = summary.total
        totalIsStale = summary.totalIsStale
        totalIsIncomplete = summary.totalIsIncomplete
        totalAsOf = summary.totalAsOf
        lastWeekByNow = summary.lastWeekByNow
        lastWeekCutoff = summary.lastWeekCutoff
        mrr = summary.mrr
        mrrIsStale = summary.mrrIsStale
        mrrIsIncomplete = summary.mrrIsIncomplete
        salesCount = sales.count
        self.salesHaveMore = salesHaveMore
        latestSales = Array(sales.prefix(8))
        self.salesError = salesError
        multipleAccounts = summary.rows.count > 1
    }

    /// Net numbers are only "today's" while `date` is still inside the LA day they were fetched for.
    public func isForToday(at date: Date) -> Bool { date >= dayStart && date < dayEnd }

    /// The total failed to refresh, or hasn't been refreshed for longer than `maxAge`.
    public func isTotalStale(at date: Date, maxAge: TimeInterval) -> Bool {
        totalIsStale || Freshness.isOutdated(totalAsOf, at: date, maxAge: maxAge)
    }

    public var formattedTotal: String? { total.map { Money.format($0, currency: totalCurrency) } }
    public var formattedMRR: String? { mrr.map { Money.format($0, currency: totalCurrency) } }

    /// Same numbers and flags, ignoring when it was generated. Used to avoid spending the
    /// widget reload budget when nothing visible changed.
    public func sameContent(as other: WidgetSnapshot) -> Bool {
        var a = self, b = other
        a.generatedAt = .distantPast
        b.generatedAt = .distantPast
        return a == b
    }
}
