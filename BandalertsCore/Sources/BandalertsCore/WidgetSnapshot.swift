import Foundation

/// What the menu bar app hands to the desktop widget: display numbers only, never keys.
/// Written to the shared App Group container after every refresh.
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
    public var mrr: Int64?
    public var mrrIsStale: Bool
    public var mrrIsIncomplete: Bool

    public init(summary: Summary, now: Date, timeZone: TimeZone = DayWindow.losAngeles) {
        let day = DayWindow.containing(now, in: timeZone)
        dayStart = day.start
        dayEnd = day.end
        generatedAt = now
        rows = summary.rows.map { row in
            Row(label: row.label,
                lines: row.lines.map { Line(currency: $0.currency, minorUnits: $0.minorUnits, countsTowardTotal: $0.countsTowardTotal) },
                isStale: row.isStale)
        }
        totalCurrency = summary.totalCurrency
        total = summary.total
        totalIsStale = summary.totalIsStale
        totalIsIncomplete = summary.totalIsIncomplete
        mrr = summary.mrr
        mrrIsStale = summary.mrrIsStale
        mrrIsIncomplete = summary.mrrIsIncomplete
    }

    /// Net numbers are only "today's" while `date` is still inside the LA day they were fetched for.
    public func isForToday(at date: Date) -> Bool { date >= dayStart && date < dayEnd }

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

public enum SharedStore {
    /// Team-prefixed App Group shared by the app and the widget extension.
    public static let appGroup = "XHTGG94645.bandalerts"
    static let fileName = "widget-snapshot.json"

    public static func url(containerURL: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)) -> URL? {
        containerURL?.appendingPathComponent(fileName)
    }

    public static func write(_ snapshot: WidgetSnapshot, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(snapshot).write(to: url, options: .atomic)
    }

    public static func read(from url: URL) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}
