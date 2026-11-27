import Foundation

// MARK: Goals

/// Revenue goals: the next MRR milestone and an optional daily revenue goal. Amounts are in
/// the total currency's minor units.
public enum Goals {
    /// $1k, $5k, $10k, then onward, so there is always a next milestone.
    public static let milestones: [Int64] = [1_000, 5_000, 10_000, 25_000, 50_000, 100_000, 250_000, 500_000, 1_000_000]
        .map { $0 * 100 }

    /// The MRR target to show: the custom one if set, otherwise the first milestone above `mrr`.
    public static func mrrTarget(for mrr: Int64, custom: Int64?) -> Int64 {
        if let custom, custom > 0 { return custom }
        return milestones.first { $0 > mrr } ?? (milestones.last! * ((mrr / milestones.last!) + 1))
    }

    public struct Progress: Sendable, Equatable {
        public var current: Int64
        public var target: Int64
        /// 0...1, for the bar.
        public var fraction: Double { target > 0 ? min(max(Double(current) / Double(target), 0), 1) : 0 }
        public var remaining: Int64 { max(target - current, 0) }
        public var isReached: Bool { current >= target }
        public init(current: Int64, target: Int64) { self.current = current; self.target = target }
    }
}

public enum GoalEvent: Sendable, Equatable {
    /// MRR reached this milestone (or the custom goal).
    case mrrMilestone(Int64)
    /// Today's revenue reached the daily goal.
    case dailyGoal(Int64)
}

/// Notices when a goal is crossed, once. The first look after launch only records where things
/// stand, so reopening the app never celebrates an old milestone.
public struct GoalTracker: Sendable {
    private var lastMRR: Int64?
    private var dailyDaySeen: Date?
    private var dailyCelebrated: Date?

    public init() {}

    public mutating func check(mrr: Int64?, customMRRGoal: Int64?, todayTotal: Int64?, dailyGoal: Int64?,
                               day: DayWindow) -> [GoalEvent] {
        var events: [GoalEvent] = []

        if let mrr {
            if let last = lastMRR, mrr > last {
                let targets = (customMRRGoal ?? 0) > 0 ? [customMRRGoal!] : Goals.milestones
                if let crossed = targets.filter({ last < $0 && $0 <= mrr }).max() {
                    events.append(.mrrMilestone(crossed))
                }
            }
            lastMRR = mrr
        }

        if let goal = dailyGoal, goal > 0, let total = todayTotal {
            let firstLookToday = dailyDaySeen != day.start
            dailyDaySeen = day.start
            if total >= goal, dailyCelebrated != day.start {
                dailyCelebrated = day.start
                if !firstLookToday { events.append(.dailyGoal(goal)) }
            }
        }
        return events
    }
}

// MARK: Day summary

/// The evening summary: how the day went, in a few facts.
public struct DaySummary: Sendable, Equatable {
    public var total: Int64?
    public var currency: String
    public var salesCount: Int
    public var salesHaveMore: Bool
    /// The account that brought in the most today (in the total currency).
    public var bestAccount: String?
    /// The country most of today's sales came from, as Stripe gives it ("US").
    public var topCountry: String?
    public var mrrGoal: Goals.Progress?
    /// See `Summary.lastWeekByNow`.
    public var lastWeekByNow: Int64?
    public var lastWeekCutoff: Date?

    public init(total: Int64?, currency: String, salesCount: Int, salesHaveMore: Bool, bestAccount: String?,
                topCountry: String?, mrrGoal: Goals.Progress?, lastWeekByNow: Int64? = nil, lastWeekCutoff: Date? = nil) {
        self.total = total; self.currency = currency; self.salesCount = salesCount; self.salesHaveMore = salesHaveMore
        self.bestAccount = bestAccount; self.topCountry = topCountry; self.mrrGoal = mrrGoal
        self.lastWeekByNow = lastWeekByNow; self.lastWeekCutoff = lastWeekCutoff
    }

    public static func make(summary: Summary, sales: [Sale], salesHaveMore: Bool, mrrGoal: Goals.Progress?) -> DaySummary {
        let best = summary.rows
            .compactMap { row in row.lines.first { $0.countsTowardTotal }.map { (row.label, $0.minorUnits) } }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }
        let countries = Dictionary(grouping: sales.compactMap(\.country), by: { $0 })
        let top = countries.max { a, b in a.value.count == b.value.count ? a.key > b.key : a.value.count < b.value.count }
        return DaySummary(total: summary.total, currency: summary.totalCurrency, salesCount: sales.count,
                          salesHaveMore: salesHaveMore, bestAccount: summary.rows.count > 1 ? best?.0 : nil,
                          topCountry: top?.key, mrrGoal: mrrGoal,
                          lastWeekByNow: summary.lastWeekByNow, lastWeekCutoff: summary.lastWeekCutoff)
    }
}
