import Foundation
import SwiftData

/// "Merchants matching `pattern` belong to `category`."
/// Patterns are stored normalised (lowercased, trimmed) and matched as a
/// case-insensitive substring of the cleaned merchant name.
@Model
final class MerchantRule {
    var pattern: String
    var category: Category?
    var createdAt: Date
    /// Made with "Always" for a person paid by transfer. Only these rules apply
    /// to transfers, matched on the exact name. Defaults so older stores open unchanged.
    var forTransfers: Bool = false

    init(pattern: String, category: Category?) {
        self.pattern = MerchantRule.normalize(pattern)
        self.category = category
        self.createdAt = .now
    }

    nonisolated static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
