import Foundation

public struct MRRResult: Sendable, Equatable {
    /// Monthly amount in minor units per lowercase currency.
    public var byCurrency: [String: Int64]
    /// Items left out because they have no fixed per-unit price (metered or tiered).
    public var skippedItems: Int

    public init(byCurrency: [String: Int64] = [:], skippedItems: Int = 0) {
        self.byCurrency = byCurrency
        self.skippedItems = skippedItems
    }
}

/// Approximate MRR: active subscriptions only, each item's price × quantity normalized to a month.
/// Coupons and discounts are ignored (v1), which is why the UI labels it "approx.".
public enum MRR {
    /// Monthly amount for one item, in (possibly fractional) minor units. nil if the interval is unknown.
    public static func monthly(unitAmount: Decimal, quantity: Int, interval: String, intervalCount: Int) -> Decimal? {
        let count = Decimal(max(intervalCount, 1))
        let perInterval = unitAmount * Decimal(quantity)
        switch interval {
        case "month": return perInterval / count
        case "year":  return perInterval / (12 * count)
        case "week":  return perInterval * 52 / (12 * count)
        case "day":   return perInterval * 365 / (12 * count)
        default:      return nil
        }
    }

    public static func compute(_ subscriptions: [Subscription]) -> MRRResult {
        var sums: [String: Decimal] = [:]
        var skipped = 0
        for sub in subscriptions where sub.status == "active" {
            for item in sub.items.data {
                let price = item.price
                guard let recurring = price.recurring,
                      recurring.usageType != "metered",
                      price.billingScheme != "tiered",
                      let unit = unitAmount(of: price),
                      let monthly = monthly(unitAmount: unit,
                                            quantity: item.quantity ?? 1,
                                            interval: recurring.interval,
                                            intervalCount: recurring.intervalCount)
                else {
                    skipped += 1
                    continue
                }
                sums[price.currency.lowercased(), default: 0] += monthly
            }
        }
        return MRRResult(byCurrency: sums.mapValues(roundToMinorUnit), skippedItems: skipped)
    }

    static func unitAmount(of price: Subscription.Price) -> Decimal? {
        if let s = price.unitAmountDecimal, let d = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")) {
            return d
        }
        return price.unitAmount.map { Decimal($0) }
    }

    static func roundToMinorUnit(_ value: Decimal) -> Int64 {
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }
}
