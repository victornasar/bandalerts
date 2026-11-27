import Foundation

/// Today's net volume for one account, as of one successful fetch.
public struct NetSnapshot: Sendable, Equatable {
    public var byCurrency: [String: Int64]
    /// Currencies the account settles in (from its balance), so a quiet day shows 0 in the right currency.
    public var settlementCurrencies: Set<String>
    public var window: DayWindow
    public var fetchedAt: Date

    public init(byCurrency: [String: Int64], settlementCurrencies: Set<String>, window: DayWindow, fetchedAt: Date) {
        self.byCurrency = byCurrency
        self.settlementCurrencies = settlementCurrencies
        self.window = window
        self.fetchedAt = fetchedAt
    }

    /// Every currency line to show: currencies with activity plus settlement currencies at 0.
    public var lines: [String: Int64] {
        var out = byCurrency
        for c in settlementCurrencies where out[c] == nil { out[c] = 0 }
        return out
    }
}

public struct MRRSnapshot: Sendable, Equatable {
    public var result: MRRResult
    public var fetchedAt: Date
    public init(result: MRRResult, fetchedAt: Date) { self.result = result; self.fetchedAt = fetchedAt }
}

/// Last good value plus the latest error. A failure never erases the last good value.
public struct Tracked<Value: Sendable & Equatable>: Sendable, Equatable {
    public private(set) var lastGood: Value?
    public private(set) var lastError: String?

    public init(lastGood: Value? = nil, lastError: String? = nil) {
        self.lastGood = lastGood
        self.lastError = lastError
    }

    public mutating func recordSuccess(_ value: Value) {
        lastGood = value
        lastError = nil
    }

    public mutating func recordFailure(_ message: String) {
        lastError = Redact.secrets(in: message)
    }

    public var isStale: Bool { lastError != nil }
}

public struct AccountReading: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var label: String
    public var net: Tracked<NetSnapshot>
    public var mrr: Tracked<MRRSnapshot>

    public init(id: UUID, label: String, net: Tracked<NetSnapshot> = .init(), mrr: Tracked<MRRSnapshot> = .init()) {
        self.id = id
        self.label = label
        self.net = net
        self.mrr = mrr
    }

    /// Today's value, or nil. A snapshot from an earlier LA day is never passed off as today's.
    public func todaysNet(now: Date, timeZone: TimeZone = DayWindow.losAngeles) -> NetSnapshot? {
        guard let snap = net.lastGood, snap.window == DayWindow.containing(now, in: timeZone) else { return nil }
        return snap
    }
}
