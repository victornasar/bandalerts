import Foundation
import Testing
@testable import BandalertsCore

@Suite("Widget snapshot")
struct WidgetSnapshotTests {
    func summary(now: Date = LA.nov26Noon) async -> Summary {
        let usd = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "Main"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.usdAccount().transport), now: now)
        let eur = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "EU"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.eurAccount().transport), now: now)
        return Summary.make([usd, eur], now: now)
    }

    @Test func carriesTheLatestThreeSales() async {
        let sale = Sale(id: "ch_1", accountLabel: "Main", amount: 4900, currency: "usd", created: LA.nov26Noon,
                        kind: .new, customerFirstName: "Sarah", place: "Austin, US", plan: "Pro monthly")
        let snap = WidgetSnapshot(summary: await summary(), sales: [sale, sale, sale, sale], salesHaveMore: true, now: LA.nov26Noon)
        #expect(snap.total == 10500 && snap.mrr == 16600)
        #expect(snap.rows.map(\.label) == ["Main", "EU"])
        #expect(snap.salesCount == 4 && snap.salesHaveMore && snap.latestSales.count == 3)
        #expect(snap.multipleAccounts)
    }

    @Test func netNumbersExpireAtLAMidnight() async {
        let snap = WidgetSnapshot(summary: await summary(), now: LA.nov26Noon)
        #expect(snap.isForToday(at: Date(timeIntervalSince1970: 1795766399)))   // 23:59:59 Nov 26
        #expect(!snap.isForToday(at: Date(timeIntervalSince1970: 1795766400)))  // 00:00 Nov 27
    }

    @Test func sameContentIgnoresTimestampOnly() async {
        let s = await summary()
        let a = WidgetSnapshot(summary: s, now: LA.nov26Noon)
        let b = WidgetSnapshot(summary: s, now: LA.nov26Noon.addingTimeInterval(30))
        #expect(a.sameContent(as: b) && a != b)
        var c = b
        c.total = 1
        #expect(!a.sameContent(as: c))
    }
}
