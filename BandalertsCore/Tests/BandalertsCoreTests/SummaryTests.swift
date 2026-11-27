import Foundation
import Testing
@testable import BandalertsCore

@Suite("Accounts, totals, staleness")
struct SummaryTests {
    let usdID = UUID()
    let eurID = UUID()

    func refreshed(_ fake: FakeStripe, id: UUID, label: String, now: Date = LA.nov26Noon,
                   from reading: AccountReading? = nil) async -> AccountReading {
        await AccountFetcher.refresh(reading ?? AccountReading(id: id, label: label),
                                     client: StripeClient(apiKey: "rk_test_fake", transport: fake.transport), now: now)
    }

    @Test func nonUSDAccountGetsItsOwnLineAndStaysOutOfTheTotal() async {
        let usd = await refreshed(.usdAccount(), id: usdID, label: "Main")
        let eur = await refreshed(.eurAccount(), id: eurID, label: "EU shop")
        let s = Summary.make([usd, eur], now: LA.nov26Noon)

        #expect(s.total == 10500)
        #expect(!s.totalIsStale && !s.totalIsIncomplete)
        #expect(s.rows[0].lines == [CurrencyLine(currency: "usd", minorUnits: 10500, countsTowardTotal: true)])
        #expect(s.rows[1].lines == [CurrencyLine(currency: "eur", minorUnits: 4200, countsTowardTotal: false)])
        #expect(s.mrr == 16600)
        #expect(s.mrrOtherCurrencies == [CurrencyLine(currency: "eur", minorUnits: 1000, countsTowardTotal: false)])
    }

    @Test func quietDayShowsZeroInTheSettlementCurrency() async {
        let quiet = FakeStripe { req in
            switch req.url!.path {
            case "/v1/balance_transactions": return try FakeStripe.ok("balance_transactions_empty")
            case "/v1/balance": return try FakeStripe.ok("balance_eur")
            default: return HTTPResponse(status: 200, body: Data(#"{"has_more":false,"data":[]}"#.utf8))
            }
        }
        let r = await refreshed(quiet, id: eurID, label: "EU")
        let s = Summary.make([r], now: LA.nov26Noon)
        #expect(s.rows[0].lines == [CurrencyLine(currency: "eur", minorUnits: 0, countsTowardTotal: false)])
        #expect(s.total == nil)  // nothing in USD; not a fake $0
    }

    @Test func failureKeepsLastGoodValueAndMarksItStale() async {
        let good = await refreshed(.usdAccount(), id: usdID, label: "Main")
        let failed = await refreshed(.failing(), id: usdID, label: "Main",
                                     now: LA.nov26Noon.addingTimeInterval(30), from: good)
        let s = Summary.make([failed], now: LA.nov26Noon.addingTimeInterval(30))

        #expect(s.total == 10500)          // never replaced with 0
        #expect(s.totalIsStale)
        #expect(s.rows[0].isStale)
        #expect(s.rows[0].error?.contains("boom") == true)
        #expect(s.mrr == 16600 && s.mrrIsStale)
    }

    @Test func firstFetchFailingShowsNoNumberNotZero() async {
        let r = await refreshed(.failing(), id: usdID, label: "Main")
        let s = Summary.make([r], now: LA.nov26Noon)
        #expect(s.total == nil)
        #expect(s.rows[0].lines.isEmpty)
        #expect(s.mrr == nil)
    }

    @Test func yesterdaysValueIsNotShownAsToday() async {
        let good = await refreshed(.usdAccount(), id: usdID, label: "Main")       // Nov 26
        let failedNextDay = await refreshed(.failing(), id: usdID, label: "Main", now: LA.nov27Noon, from: good)
        let s = Summary.make([failedNextDay], now: LA.nov27Noon)
        #expect(s.total == nil)
        #expect(s.rows[0].lines.isEmpty && s.rows[0].isStale)
    }

    @Test func oneAccountMissingMarksTotalIncomplete() async {
        let usd = await refreshed(.usdAccount(), id: usdID, label: "Main")
        let broken = await refreshed(.failing(status: 401), id: eurID, label: "Other")
        let s = Summary.make([usd, broken], now: LA.nov26Noon)
        #expect(s.total == 10500)
        #expect(s.totalIsIncomplete)
        #expect(s.rows[1].error?.contains("401") == true)
    }

    @Test func recoveryClearsStaleFlag() async {
        let failed = await refreshed(.failing(), id: usdID, label: "Main")
        let recovered = await refreshed(.usdAccount(), id: usdID, label: "Main", from: failed)
        let s = Summary.make([recovered], now: LA.nov26Noon)
        #expect(s.total == 10500 && !s.totalIsStale)
    }
}

@Suite("Age-based staleness")
struct FreshnessTests {
    func reading(fetchedAt: Date, amount: Int64 = 1000) -> AccountReading {
        var r = AccountReading(id: UUID(), label: "A")
        r.net.recordSuccess(NetSnapshot(byCurrency: ["usd": amount], settlementCurrencies: ["usd"],
                                        window: DayWindow.containing(fetchedAt), fetchedAt: fetchedAt))
        return r
    }

    @Test func outdatedOnlyPastMaxAgeAndNeverWithoutAValue() {
        let t = LA.nov26Noon
        #expect(!Freshness.isOutdated(t, at: t.addingTimeInterval(90), maxAge: 90))
        #expect(Freshness.isOutdated(t, at: t.addingTimeInterval(91), maxAge: 90))
        #expect(!Freshness.isOutdated(nil, at: t.addingTimeInterval(10_000), maxAge: 90))
    }

    @Test func totalIsAsOfTheOldestContributingFetch() {
        let older = LA.nov26Noon, newer = LA.nov26Noon.addingTimeInterval(60)
        let s = Summary.make([reading(fetchedAt: newer), reading(fetchedAt: older)], now: newer)
        #expect(s.totalAsOf == older)
        #expect(s.rows.map(\.fetchedAt) == [newer, older])
    }

    @Test func snapshotGoesStaleWithAgeEvenWithoutAnError() {
        let fetched = LA.nov26Noon
        let snap = WidgetSnapshot(summary: Summary.make([reading(fetchedAt: fetched)], now: fetched), now: fetched)
        #expect(!snap.totalIsStale)
        #expect(!snap.isTotalStale(at: fetched.addingTimeInterval(60), maxAge: 90))
        #expect(snap.isTotalStale(at: fetched.addingTimeInterval(120), maxAge: 90))
        #expect(!snap.rows[0].isStale(at: fetched.addingTimeInterval(60), maxAge: 90))
        #expect(snap.rows[0].isStale(at: fetched.addingTimeInterval(120), maxAge: 90))
    }

    @Test func noTotalMeansNoAsOf() {
        let s = Summary.make([AccountReading(id: UUID(), label: "Empty")], now: LA.nov26Noon)
        #expect(s.totalAsOf == nil)
        #expect(!WidgetSnapshot(summary: s, now: LA.nov26Noon).isTotalStale(at: LA.nov27Noon, maxAge: 90))
    }
}
