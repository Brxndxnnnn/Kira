import Foundation
import SwiftData

/// Installs the default categories on first launch (or first capture, whichever
/// happens first — an App Intent can run before the app has ever been opened).
enum Seeder {
    struct DefaultCategory: Sendable {
        let name: String
        let symbol: String
        let colorHex: String
    }

    nonisolated static let defaultCategories: [DefaultCategory] = [
        .init(name: "Food & Drink", symbol: "fork.knife", colorHex: Palette.orange),
        .init(name: "Groceries", symbol: "basket.fill", colorHex: Palette.green),
        .init(name: "Transport", symbol: "tram.fill", colorHex: Palette.blue),
        .init(name: "Shopping", symbol: "bag.fill", colorHex: Palette.pink),
        .init(name: "Bills & Utilities", symbol: "bolt.fill", colorHex: Palette.yellow),
        .init(name: "Health", symbol: "cross.case.fill", colorHex: Palette.red),
        .init(name: "Entertainment", symbol: "popcorn.fill", colorHex: Palette.purple),
        .init(name: "Travel", symbol: "airplane", colorHex: Palette.teal),
        .init(name: "Personal Care", symbol: "sparkles", colorHex: Palette.indigo),
        .init(name: "Other", symbol: "square.grid.2x2.fill", colorHex: Palette.slate),
    ]

    static func ensureDefaults(in context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<Category>()) == 0 else { return }
        for (index, item) in defaultCategories.enumerated() {
            context.insert(Category(name: item.name, symbol: item.symbol, colorHex: item.colorHex, sortOrder: index))
        }
        try context.save()
    }
}
