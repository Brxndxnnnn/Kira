import SwiftUI

/// Letters and a colour for something Kira has no category icon for: initials
/// for a person paid by PayNow ("TA" for Tan Ah Kow), a first letter for a
/// merchant ("H" for Hawker Chan). Pure, so it is unit tested.
nonisolated enum Monogram {
    /// Up to two letters: the first letter of the first two words, or one letter
    /// for a single-word or business name. Nil when the name has no letters.
    static func letters(for name: String, isPerson: Bool) -> String? {
        let words = name
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { $0.first?.isLetter == true }
        guard let first = words.first?.first else { return nil }
        guard isPerson, words.count > 1, let second = words[1].first else { return String(first).uppercased() }
        return (String(first) + String(second)).uppercased()
    }

    /// A palette colour picked from the name, the same on every launch (Swift's
    /// own hashing changes between launches), so a person keeps their colour.
    static func colorHex(for name: String) -> String {
        let sum = name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return colors[sum % colors.count]
    }

    /// Bright enough to read white letters on, and none is the grey used for "unknown".
    private static let colors = [
        Palette.orange, Palette.green, Palette.blue, Palette.pink, Palette.purple,
        Palette.teal, Palette.indigo, Palette.red, Palette.brown, Palette.mint,
    ]
}

/// The icon at the start of an expense: its category's icon when it has one,
/// otherwise initials for a person, a letter for a merchant, or the payment
/// method. Never a question mark: nothing is broken, it just isn't sorted yet.
struct ExpenseIcon: View {
    let expense: Expense
    var size: CGFloat = 40

    var body: some View {
        switch Self.style(for: expense) {
        case .received:
            CategoryIcon(symbol: "arrow.down.left", color: .green, size: size)
        case .category:
            CategoryIcon(category: expense.category, size: size)
        case .letters(let letters, let hex):
            let color = Color(hex: hex)
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(color.gradient.opacity(0.18))
                .frame(width: size, height: size)
                .overlay {
                    Text(letters)
                        .font(.system(size: size * (letters.count > 1 ? 0.36 : 0.44), weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                        .minimumScaleFactor(0.5)
                }
                .accessibilityHidden(true)
        case .symbol(let symbol):
            CategoryIcon(symbol: symbol, color: Color(.systemGray), size: size)
        }
    }

    nonisolated enum Style: Equatable {
        case received
        case category
        case letters(String, colorHex: String)
        case symbol(String)
    }

    static func style(for expense: Expense) -> Style {
        if expense.isReceived { return .received }
        if expense.category != nil { return .category }
        let name = expense.merchant
        // "PayLah! transfer" is Kira's placeholder, not a name to take letters from.
        let isPlaceholder = name == RawCapture.payLahTransferName || name.hasSuffix(" transfer")
        if !isPlaceholder, let letters = Monogram.letters(for: name, isPerson: expense.source.isTransfer) {
            return .letters(letters, colorHex: Monogram.colorHex(for: name))
        }
        return .symbol(expense.source == .manual ? "tag" : expense.source.symbol)
    }
}

/// What a capture delivered, word for word. Useful when something was misread,
/// but it reads like code, so it stays folded away until asked for.
struct CaptureDetailsDisclosure: View {
    let expense: Expense
    @State private var isExpanded = false

    static func hasDetails(_ expense: Expense) -> Bool {
        !(expense.rawInput ?? "").isEmpty || rawMerchantDiffers(expense)
    }

    private static func rawMerchantDiffers(_ expense: Expense) -> Bool {
        guard let raw = expense.rawMerchant, !raw.isEmpty else { return false }
        return raw != expense.merchant
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if Self.rawMerchantDiffers(expense), let raw = expense.rawMerchant {
                    item("Merchant as reported", raw)
                }
                if let raw = expense.rawInput, !raw.isEmpty {
                    item("Everything Kira received", raw)
                }
            }
            .padding(.top, Theme.Spacing.s)
        } label: {
            Text("What Kira received")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .tint(.secondary)
        .foregroundStyle(.secondary)
    }

    private func item(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.m)
                .background(Color.kiraFill, in: .rect(cornerRadius: Theme.Radius.icon, style: .continuous))
        }
    }
}
