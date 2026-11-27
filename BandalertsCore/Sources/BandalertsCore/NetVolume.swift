import Foundation

/// Net volume = successful payments − refunds − disputes, before Stripe fees.
/// Summed from balance transaction `amount` (gross, settlement currency), never `net`.
public enum NetVolume {
    /// Stripe `reporting_category` values that make up net volume.
    /// https://docs.stripe.com/reports/reporting-categories
    public static let includedCategories: Set<String> = [
        "charge",                    // card and other payments (types `charge`, `payment`)
        "refund",                    // refunds (negative)
        "refund_failure",            // a refund that failed, money comes back (positive)
        "dispute",                   // disputed amount withdrawn (negative)
        "dispute_reversal",          // dispute won, amount returned (positive)
        "payment_reversal",          // e.g. ACH payment returned by the bank (negative)
        "partial_capture_reversal",  // uncaptured remainder of a partial capture (negative)
    ]

    /// Used only if a transaction comes back without `reporting_category`.
    static let fallbackTypes: Set<String> = [
        "charge", "payment", "refund", "payment_refund", "payment_failure_refund", "refund_failure",
    ]

    public static func isIncluded(_ txn: BalanceTransaction) -> Bool {
        if let category = txn.reportingCategory {
            return includedCategories.contains(category)
        }
        return fallbackTypes.contains(txn.type)
    }

    /// Minor units per lowercase currency code, for transactions created inside `window`.
    public static func compute(_ transactions: [BalanceTransaction], window: DayWindow) -> [String: Int64] {
        var totals: [String: Int64] = [:]
        for txn in transactions where window.contains(unix: txn.created) && isIncluded(txn) {
            totals[txn.currency.lowercased(), default: 0] += txn.amount
        }
        return totals
    }
}
