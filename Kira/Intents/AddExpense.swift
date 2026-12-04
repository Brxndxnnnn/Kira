import AppIntents
import Foundation
import SwiftData

/// "Add an expense in Kira": for Siri and hand-built shortcuts.
struct AddExpense: AppIntent {
    static let title: LocalizedStringResource = "Add Expense"

    static let description = IntentDescription(
        "Adds an expense to Kira. Leave the category empty to let Kira choose one from the merchant.",
        categoryName: "Expenses"
    )

    static let openAppWhenRun = false

    /// `IntentCurrencyAmount` carries a `Decimal`, so the amount never passes through floating point.
    @Parameter(title: "Amount", requestValueDialog: "How much was it?")
    var amount: IntentCurrencyAmount

    @Parameter(title: "Merchant", requestValueDialog: "Where did you spend it?")
    var merchant: String

    @Parameter(title: "Category")
    var category: CategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$amount) at \(\.$merchant)") {
            \.$category
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        var capture = RawCapture(source: .siri, merchant: merchant)
        capture.presetAmount = amount.amount
        capture.presetCurrencyCode = amount.currencyCode
        capture.presetCategoryName = category?.id
        let dialog = await CaptureCoordinator.handle(capture)
        return .result(dialog: "\(dialog)")
    }
}

/// A Kira category as Shortcuts and Siri see it. Identified by name, so renaming
/// a category means re-picking it in any shortcut that used the old name.
nonisolated struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static let defaultQuery = CategoryQuery()

    let id: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", image: .init(systemName: symbol))
    }
}

nonisolated struct CategoryQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [CategoryEntity] {
        try all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [CategoryEntity] {
        try all().filter { $0.id.localizedCaseInsensitiveContains(string) }
    }

    @MainActor
    func suggestedEntities() async throws -> [CategoryEntity] {
        try all()
    }

    @MainActor
    private func all() throws -> [CategoryEntity] {
        let context = try KiraStore.container().mainContext
        return try context
            .fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
            .map { CategoryEntity(id: $0.name, symbol: $0.symbol) }
    }
}

/// Makes "Add Expense" available to Siri and Spotlight without any setup.
/// (`LogWalletTransaction` needs no entry here: it appears in the Shortcuts
/// action list on its own, which is where the automation picks it.)
nonisolated struct KiraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpense(),
            phrases: [
                "Add an expense in \(.applicationName)",
                "Add an expense to \(.applicationName)",
                "Log an expense in \(.applicationName)",
            ],
            shortTitle: "Add Expense",
            systemImageName: "plus.circle.fill"
        )
    }
}
