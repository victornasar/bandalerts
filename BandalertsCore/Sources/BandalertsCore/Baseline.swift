import Foundation

/// The comparison point for today's total: the same weekday last week, up to the same clock time.
public enum Baseline {
    /// Seven calendar days before `now`, at the same wall-clock time in `timeZone` (DST-safe).
    public static func cutoff(for now: Date, in timeZone: TimeZone = DayWindow.losAngeles) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(byAdding: .day, value: -7, to: now)!
    }

    /// The whole LA day a week before `now`'s.
    public static func window(for now: Date, in timeZone: TimeZone = DayWindow.losAngeles) -> DayWindow {
        DayWindow.containing(cutoff(for: now, in: timeZone), in: timeZone)
    }
}

/// One account's net-volume entries for the same weekday last week. Kept per entry so the
/// total "by now" can be cut at any time without another fetch. A past day doesn't change
/// (a refund issued today is created today), so it is fetched once per day.
public struct BaselineDay: Sendable, Equatable {
    public struct Entry: Sendable, Equatable {
        public var created: Int
        public var currency: String
        public var amount: Int64
    }

    public var window: DayWindow
    public var entries: [Entry]
    public var fetchedAt: Date

    /// Keeps only what `NetVolume` counts, inside `window`.
    public init(transactions: [BalanceTransaction], window: DayWindow, fetchedAt: Date) {
        self.window = window
        self.fetchedAt = fetchedAt
        entries = transactions
            .filter { window.contains(unix: $0.created) && NetVolume.isIncluded($0) }
            .map { Entry(created: $0.created, currency: $0.currency.lowercased(), amount: $0.amount) }
    }

    /// Net volume in `currency` created at or before `cutoff`.
    public func total(upTo cutoff: Date, currency: String) -> Int64 {
        let limit = cutoff.timeIntervalSince1970
        return entries.lazy
            .filter { $0.currency == currency && TimeInterval($0.created) <= limit }
            .reduce(0) { $0 + $1.amount }
    }
}
