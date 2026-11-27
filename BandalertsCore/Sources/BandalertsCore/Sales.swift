import Foundation

// MARK: Stripe objects (API version 2024-06-20)

/// A field Stripe returns either as an id string or, when expanded, as the object.
public enum Expandable<T: Decodable & Sendable & Equatable>: Decodable, Sendable, Equatable {
    case id(String)
    case object(T)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let id = try? c.decode(String.self) { self = .id(id) } else { self = .object(try c.decode(T.self)) }
    }

    public var object: T? { if case let .object(o) = self { o } else { nil } }
}

public struct StripeAddress: Decodable, Sendable, Equatable {
    public let city: String?
    public let country: String?
}

/// https://docs.stripe.com/api/charges/object (only what a sale card needs).
public struct Charge: StripeObject, Equatable {
    public struct BillingDetails: Decodable, Sendable, Equatable {
        public let name: String?
        public let address: StripeAddress?
    }
    public struct PaymentMethodDetails: Decodable, Sendable, Equatable {
        public struct Card: Decodable, Sendable, Equatable { public let country: String? }
        public let card: Card?
    }
    public struct Customer: Decodable, Sendable, Equatable {
        public let id: String
        public let name: String?
        public let address: StripeAddress?
        public let deleted: Bool?
    }
    public struct Invoice: Decodable, Sendable, Equatable {
        public struct Lines: Decodable, Sendable, Equatable { public let data: [Line] }
        public struct Line: Decodable, Sendable, Equatable {
            public let price: Price?
        }
        public struct Price: Decodable, Sendable, Equatable {
            public let product: String?
            public let nickname: String?
            public let recurring: Subscription.Recurring?
        }
        public let id: String
        /// subscription_create, subscription_cycle, subscription_update, manual, …
        public let billingReason: String?
        public let lines: Lines?
    }

    public let id: String
    public let amount: Int64
    public let currency: String
    public let created: Int
    public let status: String
    public let paid: Bool?
    public let description: String?
    public let billingDetails: BillingDetails?
    public let paymentMethodDetails: PaymentMethodDetails?
    public let customer: Expandable<Customer>?
    public let invoice: Expandable<Invoice>?
}

public struct Product: StripeObject, Equatable {
    public let id: String
    public let name: String
}

// MARK: Sale

/// One successful payment, shaped for the sale card and the Sales widget.
public struct Sale: Sendable, Equatable, Identifiable, Codable {
    public enum Kind: String, Sendable, Codable {
        /// A first subscription payment or a one-off purchase.
        case new
        /// A subscription's recurring payment.
        case renewal
    }

    public var id: String
    /// Set by the app once it knows which account the sale came from.
    public var accountID: UUID?
    public var accountLabel: String
    public var amount: Int64
    public var currency: String
    public var created: Date
    public var kind: Kind
    public var customerFirstName: String?
    /// "Austin, US", "Lyon", "DE", or nil.
    public var place: String?
    /// "Pro monthly", "Starter", or nil when Stripe doesn't say.
    public var plan: String?
    /// ISO country code as Stripe gives it ("US"), when known.
    public var country: String?

    public var formattedAmount: String { Money.format(amount, currency: currency) }

    public init(id: String, accountID: UUID? = nil, accountLabel: String, amount: Int64, currency: String, created: Date,
                kind: Kind, customerFirstName: String?, place: String?, plan: String?, country: String? = nil) {
        self.id = id; self.accountID = accountID; self.accountLabel = accountLabel; self.amount = amount
        self.currency = currency; self.created = created; self.kind = kind; self.customerFirstName = customerFirstName
        self.place = place; self.plan = plan; self.country = country
    }

    /// nil for charges that aren't a completed sale (failed, pending).
    public init?(charge: Charge, accountLabel: String, productNames: [String: String]) {
        guard charge.status == "succeeded", charge.paid != false else { return nil }
        let customer = charge.customer?.object
        let invoice = charge.invoice?.object

        id = charge.id
        self.accountLabel = accountLabel
        amount = charge.amount
        currency = charge.currency.lowercased()
        created = Date(timeIntervalSince1970: TimeInterval(charge.created))
        kind = invoice?.billingReason == "subscription_cycle" ? .renewal : .new
        customerFirstName = Self.firstName(customer?.deleted == true ? nil : customer?.name)
            ?? Self.firstName(charge.billingDetails?.name)
        let countryCode = charge.billingDetails?.address?.country ?? customer?.address?.country
            ?? charge.paymentMethodDetails?.card?.country
        country = countryCode?.isEmpty == false ? countryCode : nil
        place = Self.place(city: charge.billingDetails?.address?.city ?? customer?.address?.city, country: countryCode)
        plan = invoice?.lines?.data.compactMap(\.price).first.map { price in
            let name = price.product.flatMap { productNames[$0] } ?? price.nickname
            return [name, Self.cadence(price.recurring)].compactMap { $0 }.joined(separator: " ")
        }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Product ids whose names the plan line needs.
    public static func productIDs(in charges: [Charge]) -> Set<String> {
        Set(charges.flatMap { $0.invoice?.object?.lines?.data.compactMap { $0.price?.product } ?? [] })
    }

    static func firstName(_ full: String?) -> String? {
        guard let first = full?.split(whereSeparator: \.isWhitespace).first else { return nil }
        return String(first)
    }

    static func place(city: String?, country: String?) -> String? {
        let parts = [city, country].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    static func cadence(_ r: Subscription.Recurring?) -> String? {
        guard let r else { return nil }
        let base: String? = switch r.interval {
        case "day": "daily"
        case "week": "weekly"
        case "month": "monthly"
        case "year": "yearly"
        default: nil
        }
        guard let base else { return nil }
        if r.intervalCount == 1 { return base }
        return "every \(r.intervalCount) \(r.interval)s"
    }
}

/// Decides which sales are new since the last refresh, so a card slides in once per sale and
/// never for sales that happened before the app started watching.
public struct SalesTracker: Sendable {
    private var seen: Set<String> = []
    private var primed: Set<UUID> = []

    public init() {}

    /// Records `sales` for `account` and returns those not seen before, oldest first. The first
    /// successful call for an account returns nothing: those sales predate the app.
    public mutating func newSales(_ sales: [Sale], account: UUID) -> [Sale] {
        let fresh = sales.filter { !seen.contains($0.id) }
        seen.formUnion(sales.map(\.id))
        guard primed.contains(account) else {
            primed.insert(account)
            return []
        }
        return fresh.sorted { $0.created < $1.created }
    }
}

/// Today's sales for one account.
public struct SalesPage: Sendable, Equatable {
    /// Newest first.
    public var sales: [Sale]
    /// Stripe had more charges today than one page holds, so `sales.count` is a lower bound.
    public var hasMore: Bool
    public var productNames: [String: String]
}

public enum SalesFetcher {
    /// Charges since `since`, turned into sales. Product names come from `knownProducts` when
    /// cached; missing ones are fetched, and a product that can't be read just leaves the plan
    /// to the price's nickname.
    public static func fetch(client: StripeClient, accountLabel: String, since: Date,
                             knownProducts: [String: String]) async throws -> SalesPage {
        let list = try await client.recentCharges(since: since)
        var names = knownProducts
        for id in Sale.productIDs(in: list.data) where names[id] == nil {
            if let product = try? await client.product(id: id) { names[id] = product.name }
        }
        let sales = list.data.compactMap { Sale(charge: $0, accountLabel: accountLabel, productNames: names) }
        return SalesPage(sales: sales, hasMore: list.hasMore, productNames: names)
    }
}
