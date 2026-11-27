import Foundation
import Testing
@testable import BandalertsCore

@Suite("Cancellation")
struct CancellationTests {
    @Test func cancelledRequestIsNotRecordedAsAFailure() async {
        let good = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "Main"),
                                                client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.usdAccount().transport), now: LA.nov26Noon)
        let cancelling = FakeStripe { _ in throw URLError(.cancelled) }
        let after = await AccountFetcher.refresh(good, client: StripeClient(apiKey: "rk_test_fake", transport: cancelling.transport),
                                                 now: LA.nov26Noon.addingTimeInterval(30))
        #expect(after == good)          // not stale, last good value untouched
        #expect(!after.net.isStale && !after.mrr.isStale)
    }

    @Test func realNetworkErrorsStillCountAsFailures() async {
        let offline = FakeStripe { _ in throw URLError(.notConnectedToInternet) }
        let r = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "Main"),
                                             client: StripeClient(apiKey: "rk_test_fake", transport: offline.transport), now: LA.nov26Noon)
        #expect(r.net.isStale && r.mrr.isStale)
    }
}
