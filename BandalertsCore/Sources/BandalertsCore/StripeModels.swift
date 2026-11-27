import Foundation

/// Objects returned in Stripe list responses all have an `id`, used as the pagination cursor.
public protocol StripeObject: Decodable, Sendable {
    var id: String { get }
}

public struct StripeList<T: Decodable & Sendable>: Decodable, Sendable {
    public let data: [T]
    public let hasMore: Bool
}

/// https://docs.stripe.com/api/balance_transactions/object
public struct BalanceTransaction: StripeObject, Equatable {
    public let id: String
    /// Gross amount in the settlement currency's minor units. Fees are NOT subtracted.
    public let amount: Int64
    public let currency: String
    public let created: Int
    public let type: String
    public let reportingCategory: String?
    public let fee: Int64?
    public let net: Int64?

    public init(id: String, amount: Int64, currency: String, created: Int, type: String,
                reportingCategory: String?, fee: Int64? = nil, net: Int64? = nil) {
        self.id = id; self.amount = amount; self.currency = currency; self.created = created
        self.type = type; self.reportingCategory = reportingCategory; self.fee = fee; self.net = net
    }
}

/// https://docs.stripe.com/api/balance/balance_object (only the currencies are used).
public struct Balance: Decodable, Sendable {
    public struct Funds: Decodable, Sendable {
        public let amount: Int64
        public let currency: String
    }
    public let available: [Funds]
    public let pending: [Funds]

    /// Currencies this account holds a balance in, i.e. settles in.
    public var currencies: Set<String> {
        Set((available + pending).map { $0.currency.lowercased() })
    }
}

/// https://docs.stripe.com/api/subscriptions/object (only what MRR needs).
public struct Subscription: StripeObject, Equatable {
    public let id: String
    public let status: String
    public let items: Items

    public struct Items: Decodable, Sendable, Equatable {
        public let data: [Item]
        public let hasMore: Bool?
    }

    public struct Item: Decodable, Sendable, Equatable {
        public let id: String
        public let quantity: Int?
        public let price: Price
    }

    public struct Price: Decodable, Sendable, Equatable {
        public let id: String
        public let currency: String
        public let unitAmount: Int64?
        /// String with up to 12 decimal places, set when the price has fractional minor units.
        public let unitAmountDecimal: String?
        public let billingScheme: String?
        public let recurring: Recurring?
    }

    public struct Recurring: Decodable, Sendable, Equatable {
        public let interval: String
        public let intervalCount: Int
        public let usageType: String?
    }
}

/// Body of a Stripe error response.
struct StripeErrorEnvelope: Decodable {
    struct Inner: Decodable {
        let message: String?
        let type: String?
        let code: String?
    }
    let error: Inner
}

public enum StripeJSON {
    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}
