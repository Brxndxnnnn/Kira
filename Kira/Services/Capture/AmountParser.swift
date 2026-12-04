import Foundation

nonisolated struct ParsedAmount: Equatable, Sendable {
    let amount: Decimal
    /// ISO 4217 code.
    let currencyCode: String
    /// False when the text carried no currency (or only a bare "$") and the home currency was assumed.
    let currencyWasExplicit: Bool
}

/// Turns amount text from a capture source into an exact `Decimal` and a currency.
///
/// Apple does not document the format the Wallet Transaction trigger uses for
/// Amount, so this accepts every shape seen in the wild: "S$12.50", "$12.50",
/// "SGD 12.50", "12,50", "1.234,56 €", "US$1,234.56", "12.5", "(5.00)".
/// It returns nil rather than guess when the text is not clearly one amount;
/// the caller then files the entry for review with the raw text intact.
nonisolated enum AmountParser {
    static func parse(_ text: String?, homeCurrency: String = Money.homeCurrency) -> ParsedAmount? {
        guard let text else { return nil }
        var working = normalize(text)
        guard !working.isEmpty else { return nil }

        var negative = false
        if working.hasPrefix("("), working.hasSuffix(")") {
            negative = true
            working = String(working.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }

        // The number is everything from the first digit to the last; what is left is currency and sign.
        guard let first = working.firstIndex(where: \.isASCIIDigit),
              let last = working.lastIndex(where: \.isASCIIDigit) else { return nil }
        var numeric = String(working[first...last])
        var prefix = String(working[..<first])
        if prefix.hasSuffix(".") {
            // ".50" means 0.50, not 50.
            prefix.removeLast()
            numeric = "0." + numeric
        }
        var affix = prefix + " " + String(working[working.index(after: last)...])

        if affix.contains("-") {
            negative = true
            affix = affix.replacingOccurrences(of: "-", with: " ")
        }
        affix = affix.replacingOccurrences(of: "+", with: " ")

        guard let currency = resolveCurrency(affix, homeCurrency: homeCurrency),
              let magnitude = parseNumber(numeric) else { return nil }

        return ParsedAmount(
            amount: negative ? -magnitude : magnitude,
            currencyCode: currency.code,
            currencyWasExplicit: currency.explicit
        )
    }

    // MARK: Normalisation

    /// ASCII digits, plain spaces and a plain minus, so the rest only deals with one alphabet.
    private static func normalize(_ text: String) -> String {
        var result = ""
        for character in text {
            if character.isWhitespace {
                result.append(" ")
            } else if character.isNumber, !character.isASCII, let digit = character.wholeNumberValue, (0...9).contains(digit) {
                result.append(String(digit)) // full-width, Arabic-Indic and other digit sets
            } else if "−–—﹣－".contains(character) {
                result.append("-")
            } else if character == "’" || character == "‘" {
                result.append("'")
            } else if character == "\u{066B}" { // Arabic decimal separator
                result.append(".")
            } else if character == "\u{066C}" { // Arabic thousands separator
                result.append(",")
            } else {
                result.append(character)
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Currency

    private static let isoCodes: Set<String> = Set(Locale.Currency.isoCurrencies.map { $0.identifier.uppercased() })

    /// Symbols and local abbreviations, uppercased. A bare "$" is handled separately.
    private static let symbols: [String: String] = [
        "S$": "SGD", "SG$": "SGD",
        "US$": "USD", "A$": "AUD", "AU$": "AUD", "NZ$": "NZD", "C$": "CAD", "CA$": "CAD",
        "HK$": "HKD", "NT$": "TWD", "R$": "BRL", "MX$": "MXN",
        "RM": "MYR", "RP": "IDR", "RMB": "CNY",
        "€": "EUR", "£": "GBP", "¥": "JPY", "￥": "JPY", "JP¥": "JPY", "円": "JPY",
        "CN¥": "CNY", "元": "CNY", "₩": "KRW", "฿": "THB", "₫": "VND", "₱": "PHP", "₹": "INR",
        "₪": "ILS", "₺": "TRY", "₽": "RUB", "FR": "CHF", "FR.": "CHF",
    ]

    /// Every token around the number must be a currency we recognise, and they must agree.
    /// Unknown words mean this is not simply an amount, so the parse fails.
    private static func resolveCurrency(_ affix: String, homeCurrency: String) -> (code: String, explicit: Bool)? {
        var code: String?
        for raw in affix.split(separator: " ") {
            var token = raw.uppercased()
            // Tolerate stray punctuation such as "SGD:" or a trailing full stop.
            while let lastCharacter = token.last, ":;,".contains(lastCharacter) { token.removeLast() }
            if token.isEmpty || token == "." { continue }
            if token == "$" { continue } // generic dollar: compatible with any dollar currency, else home

            let resolved: String
            if let symbol = symbols[token] {
                resolved = symbol
            } else if token.count == 3, isoCodes.contains(token) {
                resolved = token
            } else if token.hasSuffix("$"), token.count == 4, isoCodes.contains(String(token.dropLast())) {
                resolved = String(token.dropLast()) // "SGD$"
            } else {
                return nil
            }
            if let code, code != resolved { return nil }
            code = resolved
        }
        if let code { return (code, true) }
        return (homeCurrency, false)
    }

    // MARK: Number

    /// Parses digits with optional grouping and decimal separators in either
    /// the 1,234.56 or the 1.234,56 convention.
    private static func parseNumber(_ numeric: String) -> Decimal? {
        guard numeric.allSatisfy({ $0.isASCIIDigit || ".,' ".contains($0) }) else { return nil }

        let dots = numeric.filter { $0 == "." }.count
        let commas = numeric.filter { $0 == "," }.count
        var decimalSeparator: Character?

        if dots > 0, commas > 0 {
            // Whichever comes last is the decimal separator: "1,234.56" or "1.234,56".
            let lastDot = numeric.lastIndex(of: ".")!
            let lastComma = numeric.lastIndex(of: ",")!
            decimalSeparator = lastDot > lastComma ? "." : ","
            guard (decimalSeparator == "." ? dots : commas) == 1 else { return nil }
        } else if dots + commas == 1 {
            let separator: Character = dots == 1 ? "." : ","
            let parts = numeric.split(separator: separator, omittingEmptySubsequences: false)
            let integerPart = parts[0], fractionPart = parts[1]
            // "1,234" is one thousand two hundred; "12,50" and "0,500" are decimals.
            // A single dot is always a decimal point ("1.234" is a three-decimal amount, as in KWD).
            let looksGrouped = separator == ","
                && fractionPart.count == 3
                && (1...3).contains(integerPart.count)
                && !integerPart.hasPrefix("0")
                && integerPart.allSatisfy(\.isASCIIDigit)
            decimalSeparator = looksGrouped ? nil : separator
        }
        // Otherwise: no separators, or one kind repeated ("1,234,567"), which is grouping.

        var integerText = numeric
        var fractionText = ""
        if let decimalSeparator, let index = numeric.lastIndex(of: decimalSeparator) {
            integerText = String(numeric[..<index])
            fractionText = String(numeric[numeric.index(after: index)...])
            guard fractionText.allSatisfy(\.isASCIIDigit) else { return nil }
        }

        guard let integerDigits = ungroup(integerText) else { return nil }
        let canonical = fractionText.isEmpty ? integerDigits : integerDigits + "." + fractionText
        return Decimal(string: canonical, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Removes grouping separators after checking they sit where grouping separators can:
    /// a first group of 1–3 digits, then groups of exactly three.
    private static func ungroup(_ text: String) -> String? {
        let groups = text.split(omittingEmptySubsequences: false) { ".,' ".contains($0) }
        guard let firstGroup = groups.first, groups.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }) else { return nil }
        if groups.count == 1 { return firstGroup.isEmpty ? "0" : String(firstGroup) }
        guard (1...3).contains(firstGroup.count), groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        return groups.joined()
    }
}

private nonisolated extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
