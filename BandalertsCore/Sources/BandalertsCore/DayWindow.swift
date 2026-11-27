import Foundation

/// A calendar day, midnight to midnight, in a given time zone. `end` is exclusive.
/// Built with `Calendar`, so DST days are 23 or 25 hours long as they should be.
public struct DayWindow: Sendable, Equatable, Hashable {
    public let start: Date
    public let end: Date

    public static let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }

    public static func containing(_ date: Date, in timeZone: TimeZone = losAngeles) -> DayWindow {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return DayWindow(start: start, end: end)
    }

    public func contains(_ date: Date) -> Bool { date >= start && date < end }
    public func contains(unix seconds: Int) -> Bool { contains(Date(timeIntervalSince1970: TimeInterval(seconds))) }

    /// Unix seconds for Stripe's `created[gte]`.
    public var startUnix: Int { Int(start.timeIntervalSince1970) }
    /// Unix seconds for Stripe's `created[lt]`.
    public var endUnix: Int { Int(end.timeIntervalSince1970) }
}
