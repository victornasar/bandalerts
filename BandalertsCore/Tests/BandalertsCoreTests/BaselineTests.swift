import Foundation
import Testing
@testable import BandalertsCore

@Suite("Same weekday last week, by now")
struct BaselineTests {
    /// 2026-11-19 00:00 PST, a week before LA.nov26Start.
    static let nov19Start = LA.nov26Start - 7 * 86400

    /// Last week: $30 at 01:00, $20 at 11:00, a $5 refund at 11:30, a payout (not net volume)
    /// at 11:00, €9 at 11:00, and $40 at 15:00 (after "now" = noon).
    static let lastWeekJSON = """
    {"object":"list","has_more":false,"data":[
      {"id":"l1","amount":3000,"currency":"usd","created":\(nov19Start + 3600),"type":"charge","reporting_category":"charge"},
      {"id":"l2","amount":2000,"currency":"usd","created":\(nov19Start + 11 * 3600),"type":"payment","reporting_category":"charge"},
      {"id":"l3","amount":-500,"currency":"usd","created":\(nov19Start + 11 * 3600 + 1800),"type":"refund","reporting_category":"refund"},
      {"id":"l4","amount":-9999,"currency":"usd","created":\(nov19Start + 11 * 3600),"type":"payout","reporting_category":"payout"},
      {"id":"l5","amount":900,"currency":"EUR","created":\(nov19Start + 11 * 3600),"type":"charge","reporting_category":"charge"},
      {"id":"l6","amount":4000,"currency":"usd","created":\(nov19Start + 15 * 3600),"type":"charge","reporting_category":"charge"}
    ]}
    """

    /// Today's fixtures for today, last week's JSON for last week; optionally failing last week.
    static func account(lastWeekFails: Bool = false) -> FakeStripe {
        FakeStripe { req in
            let comps = URLComponents(url: req.url!, resolvingAgainstBaseURL: false)!
            let q = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            switch comps.path {
            case "/v1/balance_transactions" where q["created[gte]"] == String(nov19Start):
                if lastWeekFails { return HTTPResponse(status: 500, body: Data(#"{"error":{"message":"boom"}}"#.utf8)) }
                return HTTPResponse(status: 200, body: Data(lastWeekJSON.utf8))
            case "/v1/balance_transactions":
                return try FakeStripe.ok(q["starting_after"] == "txn_003" ? "balance_transactions_usd_page2" : "balance_transactions_usd_page1")
            case "/v1/balance": return try FakeStripe.ok("balance_usd")
            case "/v1/subscriptions": return try FakeStripe.ok("subscriptions")
            default: return HTTPResponse(status: 404, body: Data())
            }
        }
    }

    func refresh(_ fake: FakeStripe, _ reading: AccountReading = AccountReading(id: UUID(), label: "Main"),
                 now: Date = LA.nov26Noon) async -> AccountReading {
        await AccountFetcher.refresh(reading, client: StripeClient(apiKey: "rk_test_fake", transport: fake.transport), now: now)
    }

    @Test func cutoffIsSameClockTimeAWeekAgoAcrossDST() {
        // 2026-11-05 12:00 PST; a week earlier is 2026-10-29 12:00 PDT, an hour more than 7×24h.
        let now = Date(timeIntervalSince1970: TimeInterval(LA.nov26Start - 21 * 86400 + 12 * 3600))
        let cutoff = Baseline.cutoff(for: now)
        #expect(now.timeIntervalSince(cutoff) == 7 * 86400 + 3600)
        #expect(Baseline.window(for: now) == DayWindow.containing(cutoff))
        #expect(Baseline.window(for: LA.nov26Noon).startUnix == Self.nov19Start)
    }

    @Test func totalUpToCutoffCountsOnlyNetVolumeInTheCurrency() throws {
        let list = try StripeJSON.decoder().decode(StripeList<BalanceTransaction>.self, from: Data(Self.lastWeekJSON.utf8))
        let day = BaselineDay(transactions: list.data, window: Baseline.window(for: LA.nov26Noon), fetchedAt: LA.nov26Noon)
        let cutoff = Baseline.cutoff(for: LA.nov26Noon)
        #expect(day.total(upTo: cutoff, currency: "usd") == 4500)           // 3000 + 2000 − 500
        #expect(day.total(upTo: cutoff, currency: "eur") == 900)
        #expect(day.total(upTo: Baseline.window(for: LA.nov26Noon).end, currency: "usd") == 8500)
        // The full day agrees with NetVolume's own sum.
        #expect(NetVolume.compute(list.data, window: day.window)["usd"] == 8500)
    }

    @Test func fetchesLastWeekOnceThenReusesIt() async {
        let fake = Self.account()
        let first = await refresh(fake)
        #expect(first.baseline(for: LA.nov26Noon) != nil)
        let lastWeekRequests = {
            fake.requests.filter { req in
                URLComponents(url: req.url!, resolvingAgainstBaseURL: false)!.queryItems?
                    .contains(URLQueryItem(name: "created[gte]", value: String(Self.nov19Start))) == true
            }.count
        }
        #expect(lastWeekRequests() == 1)
        _ = await refresh(fake, first, now: LA.nov26Noon.addingTimeInterval(30))
        #expect(lastWeekRequests() == 1)
        // Next day, it compares with a different day, so it fetches again.
        let nextDay = await refresh(fake, first, now: LA.nov27Noon)
        #expect(nextDay.baseline(for: LA.nov27Noon) != nil)
    }

    @Test func summaryComparesAtTheSameClockTime() async {
        let r = await refresh(Self.account())
        let s = Summary.make([r], now: LA.nov26Noon)
        #expect(s.total == 10500)
        #expect(s.lastWeekByNow == 4500)
        #expect(s.lastWeekCutoff == Baseline.cutoff(for: LA.nov26Noon))
        let snap = WidgetSnapshot(summary: s, now: LA.nov26Noon)
        #expect(snap.lastWeekByNow == 4500)
        #expect(DaySummary.make(summary: s, sales: [], salesHaveMore: false, mrrGoal: nil).lastWeekByNow == 4500)
    }

    @Test func lastWeekFailingLeavesTodayAloneAndHidesTheComparison() async {
        let r = await refresh(Self.account(lastWeekFails: true))
        let s = Summary.make([r], now: LA.nov26Noon)
        #expect(s.total == 10500 && !s.totalIsStale)
        #expect(s.lastWeekByNow == nil && s.lastWeekCutoff == nil)
    }

    @Test func hiddenWhenAnyAccountIsMissingOrStale() async {
        let good = await refresh(Self.account())
        let empty = AccountReading(id: UUID(), label: "Not loaded")
        #expect(Summary.make([good, empty], now: LA.nov26Noon).lastWeekByNow == nil)

        let failed = await refresh(.failing(), good, now: LA.nov26Noon.addingTimeInterval(30))
        let s = Summary.make([failed], now: LA.nov26Noon.addingTimeInterval(30))
        #expect(s.totalIsStale)
        #expect(s.lastWeekByNow == nil)
    }

    @Test func anAccountWithoutLastWeekHidesTheComparison() async {
        let good = await refresh(Self.account())
        let noBaseline = await refresh(Self.account(lastWeekFails: true))
        #expect(Summary.make([good, noBaseline], now: LA.nov26Noon).lastWeekByNow == nil)
    }
}
