import Foundation
import Testing
@testable import BandalertsCore

@Suite("Widget snapshot and cancellation")
struct WidgetSnapshotTests {
    func summary(now: Date = LA.nov26Noon) async -> Summary {
        let usd = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "Main"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.usdAccount().transport), now: now)
        let eur = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "EU"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.eurAccount().transport), now: now)
        return Summary.make([usd, eur], now: now)
    }

    @Test func roundTripsThroughTheSharedFile() async throws {
        let snap = WidgetSnapshot(summary: await summary(), now: LA.nov26Noon)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try #require(SharedStore.url(containerURL: dir))
        try SharedStore.write(snap, to: url)
        let back = try #require(SharedStore.read(from: url))
        #expect(back == snap)
        #expect(back.total == 10500 && back.mrr == 16600)
        #expect(back.rows.map(\.label) == ["Main", "EU"])
        #expect(back.rows[1].lines.first?.countsTowardTotal == false)
        // Only display numbers are shared; no key material in the file.
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("rk_"))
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
