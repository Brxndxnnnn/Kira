import Foundation

/// The amount as typed on the number pad. Keeps exactly what the user typed
/// (so "12." and "12.5" display as typed) and converts to `Decimal` without
/// ever passing through floating point.
nonisolated struct AmountEntry: Equatable, Sendable {
    static let maxIntegerDigits = 7
    static let maxFractionDigits = 2

    /// Canonical text: ASCII digits with at most one ".", e.g. "", "0.", "12.5".
    private(set) var text = ""

    init() {}

    /// Starts from an existing amount, for editing.
    init(amount: Decimal) {
        guard amount > 0 else { return }
        var string = "\(amount.rounded(scale: Self.maxFractionDigits))"
        // Whole amounts stay whole ("12"); anything with cents shows both digits
        // ("10.90", not "10.9"), as the amount is written everywhere else.
        if let dot = string.firstIndex(of: ".") {
            let fraction = string[string.index(after: dot)...]
            if fraction.allSatisfy({ $0 == "0" }) {
                string = String(string[..<dot])
            } else if fraction.count < Self.maxFractionDigits {
                string += String(repeating: "0", count: Self.maxFractionDigits - fraction.count)
            }
        }
        text = string
    }

    var value: Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }

    var isEmpty: Bool { text.isEmpty }

    /// Returns false when the key press is rejected (limit reached), so the UI can signal it.
    @discardableResult
    mutating func append(digit: Int) -> Bool {
        guard (0...9).contains(digit) else { return false }
        if let dot = text.firstIndex(of: ".") {
            let fractionDigits = text.distance(from: dot, to: text.endIndex) - 1
            guard fractionDigits < Self.maxFractionDigits else { return false }
            text.append("\(digit)")
            return true
        }
        if text == "0" || text.isEmpty {
            // No leading zeros: "0" then "5" is "5"; a lone "0" stays "0".
            text = "\(digit)"
            return true
        }
        guard text.count < Self.maxIntegerDigits else { return false }
        text.append("\(digit)")
        return true
    }

    @discardableResult
    mutating func appendDecimalSeparator() -> Bool {
        guard !text.contains(".") else { return false }
        text = text.isEmpty ? "0." : text + "."
        return true
    }

    /// Takes the whole text of the amount field, as the system keyboard edits it,
    /// with the same rules as typing it key by key. A comma counts as the decimal
    /// point, for keyboards that show one. Returns false, changing nothing, when
    /// the text breaks a rule (a second point, a third decimal, a letter).
    @discardableResult
    mutating func replace(with typed: String) -> Bool {
        var next = AmountEntry()
        for character in typed {
            if character == "." || character == "," {
                guard next.appendDecimalSeparator() else { return false }
            } else if character.isASCII, let digit = character.wholeNumberValue {
                guard next.append(digit: digit) else { return false }
            } else {
                return false
            }
        }
        self = next
        return true
    }

    mutating func deleteLast() {
        guard !text.isEmpty else { return }
        text.removeLast()
        if text == "0" { text = "" }
    }

    /// What the big number on screen reads: "$0", "$12.", "$1,234.50".
    func display(currency: String = Money.homeCurrency) -> String {
        let symbol = Money.symbol(for: currency)
        guard !text.isEmpty else { return symbol + "0" }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let integer = Decimal(string: String(parts[0])) ?? 0
        var result = symbol + integer.formatted(.number.grouping(.automatic).locale(Money.locale))
        if parts.count > 1 { result += "." + parts[1] }
        return result
    }
}
