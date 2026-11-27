import Foundation
import Testing
@testable import BandalertsCore

@Suite("Net volume")
struct NetVolumeTests {
    let window = DayWindow.containing(LA.nov26Noon)

    func allUSD() throws -> [BalanceTransaction] {
        try Fixture.decode(StripeList<BalanceTransaction>.self, "balance_transactions_usd_page1").data
            + Fixture.decode(StripeList<BalanceTransaction>.self, "balance_transactions_usd_page2").data
    }

    @Test func paymentsMinusRefundsAndDisputes() throws {
        let totals = NetVolume.compute(try allUSD(), window: window)
        // +10000 charge +5000 ACH payment −2000 refund −500 payment_refund −3000 dispute +1000 dispute won
        #expect(totals == ["usd": 10500])
    }

    @Test func feesAreNotSubtracted() throws {
        let txns = try allUSD()
        let totals = NetVolume.compute(txns, window: window)
        // Same included transactions summed by `net` (fees taken off) would be lower.
        let byNet = txns.filter { window.contains(unix: $0.created) && NetVolume.isIncluded($0) }.compactMap(\.net).reduce(0, +)
        #expect(byNet == 10500 - 320 - 40 - 1500)
        #expect(totals["usd"] == 10500)
        // A stripe_fee transaction is not part of net volume.
        #expect(!NetVolume.isIncluded(txns.first { $0.type == "stripe_fee" }!))
    }

    @Test func payoutsAndOtherMovementsAreIgnored() throws {
        let txns = try allUSD()
        #expect(!NetVolume.isIncluded(txns.first { $0.type == "payout" }!))
    }

    @Test func transactionAt2359YesterdayIsExcluded() throws {
        let txns = try allUSD()
        let lateYesterday = txns.first { $0.id == "txn_009" }!    // 2026-11-25 23:59:59
        let midnight = txns.first { $0.id == "txn_001" }!         // 2026-11-26 00:00:00
        #expect(NetVolume.compute([lateYesterday], window: window).isEmpty)
        #expect(NetVolume.compute([midnight], window: window) == ["usd": 10000])
    }

    @Test func refundFailureAndBankReversalsCount() {
        let t = LA.nov26Start + 100
        let txns = [
            BalanceTransaction(id: "a", amount: 5000, currency: "usd", created: t, type: "charge", reportingCategory: "charge"),
            BalanceTransaction(id: "b", amount: -1000, currency: "usd", created: t, type: "refund", reportingCategory: "refund"),
            BalanceTransaction(id: "c", amount: 1000, currency: "usd", created: t, type: "refund_failure", reportingCategory: "refund_failure"),
            BalanceTransaction(id: "d", amount: -800, currency: "usd", created: t, type: "payment_failure_refund", reportingCategory: "payment_reversal"),
        ]
        #expect(NetVolume.compute(txns, window: window) == ["usd": 4200])
    }

    @Test func currenciesAreKeptApart() {
        let t = LA.nov26Start + 100
        let txns = [
            BalanceTransaction(id: "a", amount: 5000, currency: "USD", created: t, type: "charge", reportingCategory: "charge"),
            BalanceTransaction(id: "b", amount: 3000, currency: "eur", created: t, type: "charge", reportingCategory: "charge"),
        ]
        #expect(NetVolume.compute(txns, window: window) == ["usd": 5000, "eur": 3000])
    }

    @Test func spanningDSTFallBackDayCountsAll25Hours() {
        let w = DayWindow.containing(Date(timeIntervalSince1970: 1793521800)) // 2026-11-01
        let txns = [
            BalanceTransaction(id: "early", amount: 100, currency: "usd", created: 1793516400, type: "charge", reportingCategory: "charge"),
            BalanceTransaction(id: "late", amount: 200, currency: "usd", created: 1793604600, type: "charge", reportingCategory: "charge"),
            BalanceTransaction(id: "next", amount: 400, currency: "usd", created: 1793606400, type: "charge", reportingCategory: "charge"),
        ]
        #expect(NetVolume.compute(txns, window: w) == ["usd": 300])
    }
}
