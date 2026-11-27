import Foundation

public enum Money {
    /// Stripe zero-decimal currencies: https://docs.stripe.com/currencies#zero-decimal
    static let zeroDecimal: Set<String> = [
        "bif", "clp", "djf", "gnf", "jpy", "kmf", "krw", "mga", "pyg", "rwf", "ugx", "vnd", "vuv", "xaf", "xof", "xpf",
    ]
    /// Stripe three-decimal currencies.
    static let threeDecimal: Set<String> = ["bhd", "jod", "kwd", "omr", "tnd"]

    public static func exponent(for currency: String) -> Int {
        let c = currency.lowercased()
        if zeroDecimal.contains(c) { return 0 }
        if threeDecimal.contains(c) { return 3 }
        return 2
    }

    public static func majorUnits(_ minor: Int64, currency: String) -> Decimal {
        Decimal(minor) / pow(Decimal(10), exponent(for: currency))
    }

    public static func format(_ minor: Int64, currency: String, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = currency.uppercased()
        let digits = exponent(for: currency)
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSDecimalNumber(decimal: majorUnits(minor, currency: currency))) ?? "\(currency.uppercased()) \(minor)"
    }

    /// For glanceable surfaces: "$49" for a whole amount, "$49.50" otherwise.
    public static func formatShort(_ minor: Int64, currency: String, locale: Locale = .current) -> String {
        let unit = Int64(truncating: pow(Decimal(10), exponent(for: currency)) as NSDecimalNumber)
        guard unit > 1, minor % unit == 0 else { return format(minor, currency: currency, locale: locale) }
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = currency.uppercased()
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: minor / unit)) ?? format(minor, currency: currency, locale: locale)
    }
}

public enum Redact {
    /// Masks anything that looks like a Stripe key so it can't reach the UI or logs.
    public static func secrets(in text: String) -> String {
        text.replacingOccurrences(
            of: #"\b(sk|rk|pk)_(live|test)_[A-Za-z0-9*]+"#,
            with: "$1_$2_••••",
            options: .regularExpression
        )
    }
}
