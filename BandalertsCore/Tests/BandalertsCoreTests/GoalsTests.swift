import Foundation
import Testing
@testable import BandalertsCore

@Suite("Goals and summary")
struct GoalsTests {
    let day = DayWindow.containing(LA.nov26Noon)
    let nextDay = DayWindow.containing(LA.nov26Noon.addingTimeInterval(86_400))

    @Test func nextMilestoneIsTheFirstAboveMRR() {
        #expect(Goals.mrrTarget(for: 0, custom: nil) == 100_000)            // $1k
        #expect(Goals.mrrTarget(for: 421_000, custom: nil) == 500_000)      // $4,210 → $5k
        #expect(Goals.mrrTarget(for: 500_000, custom: nil) == 1_000_000)    // exactly $5k → $10k
        #expect(Goals.mrrTarget(for: 421_000, custom: 300_000) == 300_000)  // custom wins, even if passed
        #expect(Goals.mrrTarget(for: 200_000_000, custom: nil) > 200_000_000)
    }

    @Test func progressClampsAndCountsDown() {
        let p = Goals.Progress(current: 421_000, target: 500_000)
        #expect(abs(p.fraction - 0.842) < 0.001)
        #expect(p.remaining == 79_000 && !p.isReached)
        #expect(Goals.Progress(current: 600_000, target: 500_000).fraction == 1)
    }

    @Test func celebratesACrossedMilestoneOnceAndNeverOnLaunch() {
        var t = GoalTracker()
        #expect(t.check(mrr: 520_000, customMRRGoal: nil, todayTotal: nil, dailyGoal: nil, day: day).isEmpty)  // launch, already past $5k
        #expect(t.check(mrr: 990_000, customMRRGoal: nil, todayTotal: nil, dailyGoal: nil, day: day).isEmpty)
        #expect(t.check(mrr: 1_010_000, customMRRGoal: nil, todayTotal: nil, dailyGoal: nil, day: day) == [.mrrMilestone(1_000_000)])
        #expect(t.check(mrr: 1_020_000, customMRRGoal: nil, todayTotal: nil, dailyGoal: nil, day: day).isEmpty)
        #expect(t.check(mrr: 990_000, customMRRGoal: nil, todayTotal: nil, dailyGoal: nil, day: day).isEmpty)  // dipping isn't news
    }

    @Test func dailyGoalCelebratesOncePerDay() {
        var t = GoalTracker()
        #expect(t.check(mrr: nil, customMRRGoal: nil, todayTotal: 50_000, dailyGoal: 100_000, day: day).isEmpty)
        #expect(t.check(mrr: nil, customMRRGoal: nil, todayTotal: 120_000, dailyGoal: 100_000, day: day) == [.dailyGoal(100_000)])
        #expect(t.check(mrr: nil, customMRRGoal: nil, todayTotal: 130_000, dailyGoal: 100_000, day: day).isEmpty)
        // A new day starts fresh; already past the goal on first look isn't celebrated.
        #expect(t.check(mrr: nil, customMRRGoal: nil, todayTotal: 10_000, dailyGoal: 100_000, day: nextDay).isEmpty)
        #expect(t.check(mrr: nil, customMRRGoal: nil, todayTotal: 100_000, dailyGoal: 100_000, day: nextDay) == [.dailyGoal(100_000)])
    }

    @Test func summaryPicksBestAccountAndTopCountry() async {
        let usd = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "Main"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.usdAccount().transport), now: LA.nov26Noon)
        let eur = await AccountFetcher.refresh(AccountReading(id: UUID(), label: "EU"),
                                               client: StripeClient(apiKey: "rk_test_fake", transport: FakeStripe.eurAccount().transport), now: LA.nov26Noon)
        let summary = Summary.make([usd, eur], now: LA.nov26Noon)
        func sale(_ c: String?) -> Sale {
            Sale(id: UUID().uuidString, accountLabel: "Main", amount: 100, currency: "usd", created: LA.nov26Noon,
                 kind: .new, customerFirstName: nil, place: nil, plan: nil, country: c)
        }
        let s = DaySummary.make(summary: summary, sales: [sale("US"), sale("FR"), sale("US"), sale(nil)], salesHaveMore: false,
                                mrrGoal: Goals.Progress(current: 421_000, target: 500_000))
        #expect(s.total == summary.total)
        #expect(s.salesCount == 4)
        #expect(s.topCountry == "US")
        #expect(s.bestAccount == "Main")
        #expect(s.mrrGoal?.remaining == 79_000)
    }

    @Test func saleRemembersItsCountry() throws {
        let charges = try Fixture.decode(StripeList<Charge>.self, "charges").data
        let sales = charges.compactMap { Sale(charge: $0, accountLabel: "Main", productNames: [:]) }
        #expect(sales.map(\.country) == ["US", "FR", "DE"])
    }
}
