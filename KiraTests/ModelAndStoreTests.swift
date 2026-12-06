import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Kira

struct ModelAndStoreTests {
    // MARK: Money

    @Test func formatsHomeCurrencyWithPlainDollarSign() {
        #expect(Money.format(Decimal(string: "12.5")!) == "$12.50")
        #expect(Money.format(Decimal(string: "1234.56")!) == "$1,234.56")
        #expect(Money.format(0) == "$0.00")
    }

    @Test func disambiguatesForeignCurrencies() {
        #expect(Money.format(Decimal(string: "19.99")!, currency: "USD") == "US$19.99")
        #expect(Money.format(1000, currency: "JPY") == "JP¥1,000")
        #expect(Money.symbol(for: "SGD") == "$")
    }

    @Test func roundsHalfAwayFromZero() {
        #expect(Decimal(string: "2.345")!.rounded(scale: 2) == Decimal(string: "2.35"))
        #expect(Decimal(string: "2.344")!.rounded(scale: 2) == Decimal(string: "2.34"))
        #expect(Decimal(string: "49.5")!.rounded(scale: 0) == 50)
    }

    // MARK: Seeding

    @Test func seedsDefaultCategoriesOnce() throws {
        let container = try KiraStore.makeContainer(inMemory: true)
        let context = ModelContext(container)

        try Seeder.ensureDefaults(in: context)
        try Seeder.ensureDefaults(in: context)

        let categories = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(categories.count == Seeder.defaultCategories.count)
        #expect(categories.first?.name == "Food & Drink")
        #expect(Set(categories.map(\.name)).count == categories.count)
        #expect(Set(categories.map(\.colorHex)).count == categories.count, "each category has a distinct colour")
    }

    @Test func inMemoryContainersAreIsolated() throws {
        let first = try TestSupport.makeContext()
        let second = try TestSupport.makeContext()
        TestSupport.addExpense("5", date: .now, in: first)
        try first.save()
        #expect(try first.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(try second.fetchCount(FetchDescriptor<Expense>()) == 0)
    }

    // MARK: Models

    @Test func expenseRoundTripsThroughTheStore() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let card = Card(name: "DBS Visa", colorHex: Palette.blue)
        context.insert(card)
        context.insert(Expense(
            amount: Decimal(string: "12.34")!, currencyCode: "SGD", merchant: "Toast Box",
            rawMerchant: "TOAST BOX SINGAPORE SG", category: food, card: card,
            source: .applePay, status: .needsReview, note: "kopi", rawInput: "raw"
        ))
        try context.save()

        let fetched = try #require(try ModelContext(context.container).fetch(FetchDescriptor<Expense>()).first)
        #expect(fetched.amount == Decimal(string: "12.34"))
        #expect(fetched.currencyCode == "SGD")
        #expect(fetched.merchant == "Toast Box")
        #expect(fetched.rawMerchant == "TOAST BOX SINGAPORE SG")
        #expect(fetched.category?.name == "Food & Drink")
        #expect(fetched.card?.name == "DBS Visa")
        #expect(fetched.source == .applePay)
        #expect(fetched.status == .needsReview)
        #expect(fetched.note == "kopi")
        #expect(fetched.rawInput == "raw")
    }

    @Test func unknownSourceAndStatusValuesSurvive() {
        let expense = Expense(amount: 1, merchant: "x")
        expense.sourceRaw = "bankNotification"
        expense.statusRaw = "somethingNew"
        #expect(expense.source.rawValue == "bankNotification")
        #expect(expense.source.label == "Banknotification")
        // An unrecognised status is treated as needing a look rather than silently trusted.
        #expect(expense.status == .needsReview)
    }

    @Test func deletingACategoryKeepsItsExpenses() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let expense = TestSupport.addExpense("5", category: food, date: .now, in: context)
        context.insert(MerchantRule(pattern: "  Toast Box ", category: food))
        try context.save()

        context.delete(food)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(expense.category == nil)
        #expect(expense.category.displayName == "Uncategorised")
        // Rules pointing at the deleted category go with it.
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
    }

    @Test func deletingACardKeepsItsExpenses() throws {
        let context = try TestSupport.makeContext()
        let card = Card(name: "DBS Visa", colorHex: Palette.blue)
        context.insert(card)
        let expense = TestSupport.addExpense("5", card: card, date: .now, in: context)
        try context.save()

        context.delete(card)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(expense.card == nil)
    }

    @Test func merchantRulePatternIsNormalised() {
        #expect(MerchantRule(pattern: "  Toast Box ", category: nil).pattern == "toast box")
    }

    @Test func cardPrefersNickname() {
        let card = Card(name: "DBS Altitude Visa", colorHex: Palette.blue)
        #expect(card.displayName == "DBS Altitude Visa")
        card.nickname = "  "
        #expect(card.displayName == "DBS Altitude Visa")
        card.nickname = "Altitude"
        #expect(card.displayName == "Altitude")
    }

    @Test func blankMerchantHasAFallbackName() {
        #expect(Expense(amount: 1, merchant: "  ").displayMerchant == "Unknown merchant")
        #expect(Expense(amount: 1, merchant: "Koufu").displayMerchant == "Koufu")
    }

    // MARK: Editor

    @Test func editorCreatesAManualExpense() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let model = ExpenseEditorViewModel()
        #expect(model.canSave == false)
        #expect(model.save(in: context) == nil)

        model.entry.append(digit: 7)
        model.entry.appendDecimalSeparator()
        model.entry.append(digit: 5)
        model.merchant = "  Koufu "
        model.category = food
        model.note = " lunch "
        let saved = try #require(model.save(in: context))

        #expect(saved.amount == Decimal(string: "7.5"))
        #expect(saved.merchant == "Koufu")
        #expect(saved.note == "lunch")
        #expect(saved.source == .manual)
        #expect(saved.status == .confirmed)
        #expect(saved.currencyCode == "SGD")
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
    }

    @Test func editorFallsBackToCategoryNameForMerchant() throws {
        let context = try TestSupport.makeContext()
        let model = ExpenseEditorViewModel()
        model.entry.append(digit: 3)
        model.category = try TestSupport.category("Transport", in: context)
        #expect(model.save(in: context)?.merchant == "Transport")

        let bare = ExpenseEditorViewModel()
        bare.entry.append(digit: 3)
        #expect(bare.save(in: context)?.merchant == "Expense")
    }

    @Test func editorUpdatesInPlaceAndConfirms() throws {
        let context = try TestSupport.makeContext()
        let original = TestSupport.addExpense("0", currency: "USD", merchant: "", date: .now, status: .needsReview, in: context)
        try context.save()

        let model = ExpenseEditorViewModel(editing: original)
        #expect(model.isEditing)
        #expect(model.entry.isEmpty)
        model.entry.append(digit: 9)
        model.merchant = "Apple.com"
        let saved = try #require(model.save(in: context))

        #expect(saved === original)
        #expect(original.amount == 9)
        #expect(original.merchant == "Apple.com")
        #expect(original.currencyCode == "USD", "editing keeps the original currency")
        #expect(original.status == .confirmed)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
    }

    @Test func editorStampsCardLastUsed() throws {
        let context = try TestSupport.makeContext()
        let card = Card(name: "DBS Visa", colorHex: Palette.blue)
        context.insert(card)
        let model = ExpenseEditorViewModel()
        model.entry.append(digit: 1)
        model.card = card
        model.date = TestSupport.date(2026, 3, 1)
        model.save(in: context)
        #expect(card.lastUsedAt == TestSupport.date(2026, 3, 1))
    }

    // MARK: Sample data

    @Test func sampleDataIsDeterministic() throws {
        let now = TestSupport.date(2026, 3, 15)
        func snapshot() throws -> [String] {
            let container = SampleData.makeContainer(populated: true, now: now)
            return try container.mainContext
                .fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date), SortDescriptor(\.merchant)]))
                .map { "\($0.merchant)|\($0.amount)|\($0.date.timeIntervalSince1970)" }
        }
        let first = try snapshot()
        #expect(first.count > 40)
        #expect(first == (try snapshot()))
    }
}
