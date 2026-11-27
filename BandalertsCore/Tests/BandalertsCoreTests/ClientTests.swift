import Foundation
import Testing
@testable import BandalertsCore

@Suite("Stripe client")
struct ClientTests {
    @Test func followsPaginationAndSendsTheLADayWindow() async throws {
        let fake = FakeStripe.usdAccount()
        let client = StripeClient(apiKey: "rk_test_fake", transport: fake.transport)
        let window = DayWindow.containing(LA.nov26Noon)

        let txns = try await client.balanceTransactions(in: window)

        #expect(txns.map(\.id) == ["txn_001", "txn_002", "txn_003", "txn_004", "txn_005", "txn_006", "txn_007", "txn_008", "txn_009"])
        let queries = fake.requests.map { req in
            Dictionary(uniqueKeysWithValues: URLComponents(url: req.url!, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        }
        #expect(queries.count == 2)
        #expect(queries[0]["created[gte]"] == "1795680000")
        #expect(queries[0]["created[lt]"] == "1795766400")
        #expect(queries[0]["limit"] == "100")
        #expect(queries[0]["starting_after"] == nil)
        #expect(queries[1]["starting_after"] == "txn_003")
        #expect(queries[1]["created[gte]"] == "1795680000")
    }

    @Test func sendsBearerKeyAndPinnedVersion() async throws {
        let fake = FakeStripe.usdAccount()
        _ = try await StripeClient(apiKey: "rk_test_fake", transport: fake.transport).balance()
        let req = try #require(fake.requests.first)
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer rk_test_fake")
        #expect(req.value(forHTTPHeaderField: "Stripe-Version") == StripeClient.apiVersion)
        #expect(req.url?.host == "api.stripe.com")
    }

    @Test func stopsRatherThanReturningAPartialList() async throws {
        let endless = FakeStripe { _ in try FakeStripe.ok("balance_transactions_usd_page1") }  // has_more forever
        let client = StripeClient(apiKey: "rk_test_fake", transport: endless.transport)
        await #expect(throws: StripeError.tooManyPages(limit: 3)) {
            let _: [BalanceTransaction] = try await client.listAll("/v1/balance_transactions", query: [], maxPages: 3)
        }
    }

    @Test func surfacesStripesPermissionMessageWithKeyRedacted() async throws {
        let fake = FakeStripe { _ in HTTPResponse(status: 403, body: try Fixture.data("error_permission")) }
        let client = StripeClient(apiKey: "rk_test_fake", transport: fake.transport)
        do {
            try await client.checkAccess()
            Issue.record("expected failure")
        } catch let error as StripeError {
            let text = error.localizedDescription
            #expect(text.contains("rak_subscription_read"))
            #expect(!text.contains("rk_test_****"))
            #expect(text.contains("Stripe 403"))
        }
    }

    @Test func clientNeverPrintsItsKey() {
        let client = StripeClient(apiKey: "rk_live_supersecret123")
        #expect(!String(describing: client).contains("supersecret"))
        #expect(!String(reflecting: client).contains("supersecret"))
        var dumped = ""
        dump(client, to: &dumped)
        #expect(!dumped.contains("supersecret"))
    }

    @Test func redactsKeysInText() {
        #expect(Redact.secrets(in: "bad key rk_live_abc123XYZ here") == "bad key rk_live_•••• here")
        #expect(Redact.secrets(in: "sk_test_51Habc") == "sk_test_••••")
    }
}
