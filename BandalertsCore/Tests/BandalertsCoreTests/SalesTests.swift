import Foundation
import Testing
@testable import BandalertsCore

@Suite("Sales")
struct SalesTests {
    private func charges() throws -> [Charge] {
        try Fixture.decode(StripeList<Charge>.self, "charges").data
    }

    @Test func turnsChargesIntoSaleCards() throws {
        let sales = try charges().compactMap { Sale(charge: $0, accountLabel: "Main", productNames: ["prod_pro": "Pro"]) }
        #expect(sales.map(\.id) == ["ch_new", "ch_renewal", "ch_oneoff"])   // the failed charge isn't a sale

        let new = sales[0]
        #expect(new.kind == .new)
        #expect(new.customerFirstName == "Sarah")
        #expect(new.place == "Austin, US")
        #expect(new.plan == "Pro monthly")
        #expect(new.formattedAmount == "$49.00")

        let renewal = sales[1]
        #expect(renewal.kind == .renewal)
        #expect(renewal.customerFirstName == "Marc")          // falls back to the customer's name
        #expect(renewal.place == "Lyon, FR")                    // and the customer's address
        #expect(renewal.plan == "Starter yearly")               // product unreadable: price nickname
        #expect(renewal.currency == "eur")

        let oneOff = sales[2]
        #expect(oneOff.kind == .new)
        #expect(oneOff.customerFirstName == nil)
        #expect(oneOff.place == "DE")                           // only the card's country is known
        #expect(oneOff.plan == nil)
    }

    @Test func noCardsForSalesFromBeforeTheAppWasWatching() throws {
        let account = UUID()
        let sales = try charges().compactMap { Sale(charge: $0, accountLabel: "Main", productNames: [:]) }
        var tracker = SalesTracker()

        #expect(tracker.newSales(Array(sales.suffix(2)), account: account).isEmpty)   // first look: history
        let fresh = tracker.newSales(sales, account: account)
        #expect(fresh.map(\.id) == ["ch_new"])
        #expect(tracker.newSales(sales, account: account).isEmpty)                    // never twice
    }

    @Test func freshSalesComeOldestFirst() {
        let account = UUID()
        func sale(_ id: String, _ t: TimeInterval) -> Sale {
            Sale(id: id, accountLabel: "A", amount: 100, currency: "usd", created: Date(timeIntervalSince1970: t),
                 kind: .new, customerFirstName: nil, place: nil, plan: nil)
        }
        var tracker = SalesTracker()
        _ = tracker.newSales([], account: account)
        #expect(tracker.newSales([sale("b", 20), sale("a", 10)], account: account).map(\.id) == ["a", "b"])
    }

    @Test func fetchExpandsCustomerAndInvoiceAndNamesProducts() async throws {
        let fake = FakeStripe { req in
            switch req.url!.path {
            case "/v1/charges": return try FakeStripe.ok("charges")
            case "/v1/products/prod_pro": return HTTPResponse(status: 200, body: Data(#"{"id":"prod_pro","name":"Pro"}"#.utf8))
            default: return HTTPResponse(status: 403, body: try Fixture.data("error_permission"))
            }
        }
        let client = StripeClient(apiKey: "rk_test_fake", transport: fake.transport)
        let page = try await SalesFetcher.fetch(client: client, accountLabel: "Main",
                                                since: Date(timeIntervalSince1970: 1795680000), knownProducts: [:])

        #expect(page.sales.first?.plan == "Pro monthly")
        #expect(page.productNames == ["prod_pro": "Pro"])
        let items = URLComponents(url: fake.requests[0].url!, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(items.filter { $0.name == "expand[]" }.map(\.value) == ["data.customer", "data.invoice"])
        #expect(items.first { $0.name == "created[gte]" }?.value == "1795680000")

        // Cached names aren't fetched again.
        let before = fake.requests.count
        _ = try await SalesFetcher.fetch(client: client, accountLabel: "Main",
                                         since: Date(timeIntervalSince1970: 1795680000), knownProducts: page.productNames)
        #expect(fake.requests.count == before + 2)   // charges + the unreadable product only
    }
}

@Suite("Short money")
struct ShortMoneyTests {
    let us = Locale(identifier: "en_US")
    @Test func dropsCentsOnlyWhenWhole() {
        #expect(Money.formatShort(4900, currency: "usd", locale: us) == "$49")
        #expect(Money.formatShort(4950, currency: "usd", locale: us) == "$49.50")
        #expect(Money.formatShort(1_234_500, currency: "usd", locale: us) == "$12,345")
        #expect(Money.formatShort(-500, currency: "usd", locale: us) == "-$5")
        #expect(Money.formatShort(500, currency: "jpy", locale: us) == "¥500")
    }
}
