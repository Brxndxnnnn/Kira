import Foundation
import SwiftData
import SwiftUI

@Model
final class Card {
    /// Name exactly as Wallet reports it. This is the lookup key for captures.
    var name: String
    /// Optional friendlier name chosen by the user.
    var nickname: String?
    /// "#RRGGBB"
    var colorHex: String
    var lastUsedAt: Date?

    @Relationship(deleteRule: .nullify, inverse: \Expense.card)
    var expenses: [Expense] = []

    init(name: String, nickname: String? = nil, colorHex: String, lastUsedAt: Date? = nil) {
        self.name = name
        self.nickname = nickname
        self.colorHex = colorHex
        self.lastUsedAt = lastUsedAt
    }

    var displayName: String {
        if let nickname, !nickname.trimmingCharacters(in: .whitespaces).isEmpty { return nickname }
        return name
    }

    var color: Color { Color(hex: colorHex) }
}
