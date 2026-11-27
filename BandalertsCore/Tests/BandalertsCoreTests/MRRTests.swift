import Foundation
import Testing
@testable import BandalertsCore

@Suite("MRR")
struct MRRTests {
    @Test func monthlyIsUnchanged() {
        #expect(MRR.monthly(unitAmount: 2900, quantity: 1, interval: "month", intervalCount: 1) == 2900)
    }

    @Test func yearlyIsDividedBy12() {
        #expect(MRR.monthly(unitAmount: 30000, quantity: 1, interval: "year", intervalCount: 1) == 2500)
    }

    @Test func weeklyIsTimes52Over12() {
        #expect(MRR.monthly(unitAmount: 1200, quantity: 1, interval: "week", intervalCount: 1) == 5200)
    }

    @Test func quantityMultiplies() {
        #expect(MRR.monthly(unitAmount: 1000, quantity: 3, interval: "month", intervalCount: 1) == 3000)
        #expect(MRR.monthly(unitAmount: 12000, quantity: 2, interval: "year", intervalCount: 1) == 2000)
    }

    @Test func intervalCountSpreadsTheAmount() {
        #expect(MRR.monthly(unitAmount: 9000, quantity: 1, interval: "month", intervalCount: 3) == 3000)
    }

    @Test func fixtureTotalsOnlyActiveSubscriptions() throws {
        let subs = try Fixture.decode(StripeList<Subscription>.self, "subscriptions").data
        let result = MRR.compute(subs)
        // 2900 monthly + 2500 yearly + 3×1000 seats + 5200 weekly + 3000 quarterly; trialing & canceled excluded
        #expect(result.byCurrency["usd"] == 16600)
        #expect(result.byCurrency["eur"] == 1000)
        #expect(result.skippedItems == 1)   // metered item has no fixed price
    }

    @Test func fractionalMonthsRoundToNearestCent() throws {
        let json = #"""
        {"object":"list","has_more":false,"data":[{"id":"sub_x","status":"active","items":{"has_more":false,"data":[
          {"id":"si_1","quantity":1,"price":{"id":"p1","currency":"usd","unit_amount":1000,"unit_amount_decimal":"1000","billing_scheme":"per_unit","recurring":{"interval":"year","interval_count":1,"usage_type":"licensed"}}},
          {"id":"si_2","quantity":1,"price":{"id":"p2","currency":"usd","unit_amount":null,"unit_amount_decimal":"0.5","billing_scheme":"per_unit","recurring":{"interval":"month","interval_count":1,"usage_type":"licensed"}}}
        ]}}]}
        """#
        let subs = try StripeJSON.decoder().decode(StripeList<Subscription>.self, from: Data(json.utf8)).data
        // 1000/12 = 83.33 + 0.5 = 83.83 → 84
        #expect(MRR.compute(subs).byCurrency["usd"] == 84)
    }
}
