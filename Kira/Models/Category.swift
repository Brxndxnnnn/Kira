import Foundation
import SwiftData
import SwiftUI

@Model
final class Category {
    var name: String
    /// SF Symbol name.
    var symbol: String
    /// "#RRGGBB"
    var colorHex: String
    var sortOrder: Int

    @Relationship(deleteRule: .nullify, inverse: \Expense.category)
    var expenses: [Expense] = []

    @Relationship(deleteRule: .cascade, inverse: \MerchantRule.category)
    var rules: [MerchantRule] = []

    init(name: String, symbol: String, colorHex: String, sortOrder: Int = 0) {
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }

    var color: Color { Color(hex: colorHex) }
}

/// Presentation for "a category, or none". Expenses keep a nil category until
/// a rule or the user assigns one, so every screen needs the same fallback.
extension Optional where Wrapped == Category {
    var displayName: String { self?.name ?? "Uncategorized" }
    var displaySymbol: String { self?.symbol ?? "questionmark" }
    var displayColor: Color { self?.color ?? Color(.systemGray) }
}
