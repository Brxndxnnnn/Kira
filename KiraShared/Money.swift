import Foundation

/// Currency formatting. All money in Kira is `Decimal`; `Double` appears only
/// where a drawing API demands it (chart geometry, animation interpolation).
nonisolated enum Money {
    static let homeCurrency = "SGD"

    /// Formatting is pinned to Singapore conventions so SGD reads as "$12.50"
    /// and other currencies are disambiguated ("US$12.50") whatever the device region.
    static let locale = Locale(identifier: "en_SG")

    static func format(_ amount: Decimal, currency: String = homeCurrency) -> String {
        amount.formatted(.currency(code: currency).locale(locale))
    }

    /// Whole-dollar format for tight spaces such as chart labels.
    static func formatCompact(_ amount: Decimal, currency: String = homeCurrency) -> String {
        amount.formatted(.currency(code: currency).precision(.fractionLength(0)).locale(locale))
    }

    /// Decimal places of the currency's minor unit: 2 for SGD, 0 for JPY, 3 for KWD.
    static func minorUnitDigits(for currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    /// One minor unit of the currency, e.g. 0.01 for SGD.
    static func minorUnit(for currency: String) -> Decimal {
        Decimal(sign: .plus, exponent: -minorUnitDigits(for: currency), significand: 1)
    }

    static func symbol(for currency: String = homeCurrency) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.currencySymbol ?? currency
    }
}

nonisolated extension Decimal {
    /// For geometry and animation only. Never feed this back into money maths.
    var doubleValue: Double { NSDecimalNumber(decimal: self).doubleValue }

    func rounded(scale: Int = 2) -> Decimal {
        var input = self
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }
}
