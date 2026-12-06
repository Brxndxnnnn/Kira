import Foundation
import SwiftData
import Testing
import UIKit
@testable import Kira

struct CSVExporterTests {
    private let zone = TimeZone(identifier: "Asia/Singapore")!

    private func row(
        merchant: String = "Toast Box", amount: String? = "12.50", currency: String = "SGD",
        category: String = "Food & Drink", card: String = "DBS", note: String = "", original: String = ""
    ) -> CSVExporter.Row {
        .init(
            date: TestSupport.date(2026, 3, 5, hour: 9, minute: 7), merchant: merchant,
            amount: amount.map { Decimal(string: $0)! }, currencyCode: currency, category: category, card: card,
            source: "Apple Pay", status: "Confirmed", note: note, originalMerchant: original
        )
    }

    private func lines(_ rows: [CSVExporter.Row]) -> [String] {
        CSVExporter.csv(rows: rows, timeZone: zone).components(separatedBy: "\r\n")
    }

    @Test func headerOnlyWhenEmpty() {
        #expect(CSVExporter.csv(rows: []) == "Date,Time,Merchant,Amount,Currency,Category,Card,Source,Status,Note,Original Merchant,Type\r\n")
    }

    @Test func plainRow() {
        let output = lines([row()])
        #expect(output.count == 3) // header, row, trailing empty after final CRLF
        #expect(output[1] == "2026-03-05,09:07,Toast Box,12.50,SGD,Food & Drink,DBS,Apple Pay,Confirmed,,,Spent")
    }

    @Test func datesUseTheGivenTimeZone() {
        let late = CSVExporter.Row(
            date: TestSupport.date(2026, 3, 5, hour: 23, minute: 30), merchant: "A", amount: 1, currencyCode: "SGD",
            category: "", card: "", source: "", status: "", note: "", originalMerchant: ""
        )
        let utc = CSVExporter.csv(rows: [late], timeZone: TimeZone(identifier: "UTC")!)
        #expect(utc.contains("2026-03-05,15:30,"))
        let tokyo = CSVExporter.csv(rows: [late], timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(tokyo.contains("2026-03-06,00:30,"))
    }

    @Test(arguments: [
        ("plain", "plain"),
        ("a,b", "\"a,b\""),
        ("say \"hi\"", "\"say \"\"hi\"\"\""),
        ("two\nlines", "\"two\nlines\""),
        ("two\r\nlines", "\"two\r\nlines\""),
        ("", ""),
        ("  spaced  ", "  spaced  "),
        ("Café 咖啡", "Café 咖啡"),
    ])
    func quoting(_ input: String, _ expected: String) {
        #expect(CSVExporter.escape(input) == expected)
    }

    @Test(arguments: [
        ("=SUM(A1:A9)", "'=SUM(A1:A9)"),
        ("+65 6123 4567", "'+65 6123 4567"),
        ("-discount", "'-discount"),
        ("@home", "'@home"),
        ("=1,2", "\"'=1,2\""),
        ("7-Eleven", "7-Eleven"),
        ("A=B", "A=B"),
    ])
    func formulaLookingTextIsNeutralised(_ input: String, _ expected: String) {
        #expect(CSVExporter.escape(text: input) == expected)
    }

    @Test func amountsAreExactAndLocaleIndependent() {
        #expect(CSVExporter.plain(Decimal(string: "1234567.89")!) == "1234567.89")
        #expect(CSVExporter.plain(Decimal(string: "0.1")! + Decimal(string: "0.2")!) == "0.30")
        #expect(CSVExporter.plain(1200) == "1200.00")
        #expect(CSVExporter.plain(Decimal(string: "4.8")!) == "4.80")
        #expect(CSVExporter.plain(1200, currency: "JPY") == "1200")
        #expect(CSVExporter.plain(Decimal(string: "1.234")!, currency: "KWD") == "1.234")
        #expect(CSVExporter.plain(Decimal(string: "1.2345")!) == "1.2345")
        #expect(CSVExporter.plain(Decimal(string: "0.05")!) == "0.05")
    }

    @Test func unknownAmountIsBlankNotZero() {
        #expect(lines([row(amount: nil)])[1].contains("Toast Box,,SGD"))
    }

    @Test func fileNameCarriesTheDate() {
        #expect(CSVExporter.fileName(now: TestSupport.date(2026, 12, 5), timeZone: zone) == "Kira Expenses 2026-12-05.csv")
    }

    @MainActor @Test func exportWritesEveryExpenseNewestFirst() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let card = Card(name: "DBS Altitude Visa", nickname: "Altitude", colorHex: Palette.slate)
        context.insert(card)
        TestSupport.addExpense("4.80", merchant: "Kopi, Teh & Co", category: food, card: card, date: TestSupport.date(2026, 3, 1), note: "with \"Sam\"", in: context)
        TestSupport.addExpense("19.99", currency: "USD", merchant: "Apple.com", date: TestSupport.date(2026, 3, 2), in: context)
        TestSupport.addExpense("0", merchant: "", date: TestSupport.date(2026, 3, 3), status: .needsReview, in: context)
        try context.save()

        let export = try CSVExporter.export(from: context, now: TestSupport.date(2026, 3, 4))
        defer { CSVExporter.removeExportedFiles() }
        #expect(export.expenseCount == 3)
        #expect(export.url.pathExtension == "csv")

        let data = try Data(contentsOf: export.url)
        #expect(Array(data.prefix(3)) == [0xEF, 0xBB, 0xBF])
        let text = try #require(String(data: data.dropFirst(3), encoding: .utf8))
        let rows = text.components(separatedBy: "\r\n")
        #expect(rows.count == 5)
        #expect(rows[1].contains(",,,SGD,,,Added manually,Needs review,,"))
        #expect(rows[2].contains("Apple.com,19.99,USD"))
        #expect(rows[3].contains("\"Kopi, Teh & Co\",4.80,SGD,Food & Drink,Altitude,Added manually,Confirmed,\"with \"\"Sam\"\"\","))
    }

    @MainActor @Test func exportReplacesEarlierFiles() throws {
        let context = try TestSupport.makeContext()
        let first = try CSVExporter.export(from: context, now: TestSupport.date(2026, 3, 4))
        let second = try CSVExporter.export(from: context, now: TestSupport.date(2026, 3, 5))
        defer { CSVExporter.removeExportedFiles() }
        #expect(!FileManager.default.fileExists(atPath: first.url.path))
        #expect(FileManager.default.fileExists(atPath: second.url.path))
    }
}

@MainActor
struct DataEraserTests {
    @Test func eraseReturnsToAFreshInstall() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        food.name = "Makan"
        let custom = Category(name: "Pets", symbol: "pawprint.fill", colorHex: Palette.brown, sortOrder: 99)
        context.insert(custom)
        let card = Card(name: "DBS", colorHex: Palette.slate)
        context.insert(card)
        context.insert(MerchantRule(pattern: "vet", category: custom))
        TestSupport.addExpense("12.50", category: food, card: card, date: .now, in: context)
        TestSupport.addExpense("80", category: custom, date: .now, in: context)
        try context.save()

        let suite = "eraser-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: AppSettings.Key.notifications)
        defaults.set(true, forKey: AppSettings.Key.onboardingCompleted)
        defaults.set(5, forKey: AppSettings.Key.setupGuideStep)
        defaults.set(123.0, forKey: AppSettings.Key.verifyStartedAt)
        defaults.set(AppSettings.Appearance.dark.rawValue, forKey: AppSettings.Key.appearance)

        let journal = CaptureJournal(fileURL: URL.temporaryDirectory.appending(path: "\(UUID().uuidString).jsonl"))
        journal.append(RawCapture(source: .applePay, merchant: "X", amount: "1", card: nil))
        #expect(journal.pending().count == 1)

        try DataEraser.eraseAll(in: context, journal: journal, defaults: defaults)

        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Card>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
        let names = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)])).map(\.name)
        #expect(names == Seeder.defaultCategories.map(\.name))
        #expect(journal.pending().isEmpty)
        for key in AppSettings.Key.all { #expect(defaults.object(forKey: key) == nil) }
    }

    @Test func appearanceChoices() {
        #expect(AppSettings.Appearance.allCases.map(\.title) == ["System", "Light", "Dark"])
        #expect(AppSettings.Appearance(rawValue: "dark") == .dark)
        #expect(AppSettings.Appearance(rawValue: "sepia") == nil, "anything unknown falls back to System")
    }

    @Test func eraseOnAnEmptyStoreIsHarmless() throws {
        let context = try TestSupport.makeContext()
        let suite = "eraser-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let journal = CaptureJournal(fileURL: URL.temporaryDirectory.appending(path: "\(UUID().uuidString).jsonl"))
        try DataEraser.eraseAll(in: context, journal: journal, defaults: defaults)
        #expect(try context.fetchCount(FetchDescriptor<Category>()) == Seeder.defaultCategories.count)
    }
}

@MainActor
struct CategoryManagerTests {
    @Test func namesMustBeFilledAndUnique() throws {
        let context = try TestSupport.makeContext()
        let all = try context.fetch(FetchDescriptor<Category>())
        let food = try TestSupport.category("Food & Drink", in: context)
        #expect(CategoryManager.problem(withName: "   ", editing: nil, among: all) == .empty)
        #expect(CategoryManager.problem(withName: " food & drink ", editing: nil, among: all) == .taken)
        #expect(CategoryManager.problem(withName: "Food & Drink", editing: food, among: all) == nil)
        #expect(CategoryManager.problem(withName: "Groceries", editing: food, among: all) == .taken)
        #expect(CategoryManager.problem(withName: "Pets", editing: nil, among: all) == nil)
    }

    @Test func newCategoriesGoLast() throws {
        let context = try TestSupport.makeContext()
        let pets = CategoryManager.save(name: "  Pets ", symbol: "pawprint.fill", colorHex: Palette.brown, editing: nil, in: context)
        #expect(pets.name == "Pets")
        #expect(pets.sortOrder == Seeder.defaultCategories.count)
        let sorted = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(sorted.last?.name == "Pets")
    }

    @Test func editingKeepsExpensesAndRules() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let expense = TestSupport.addExpense("5", merchant: "Koufu", category: food, date: .now, in: context)
        context.insert(MerchantRule(pattern: "koufu", category: food))
        CategoryManager.save(name: "Makan", symbol: "cup.and.saucer.fill", colorHex: Palette.red, editing: food, in: context)
        #expect(expense.category?.name == "Makan")
        #expect(try Categorizer.category(for: "Koufu", in: context)?.name == "Makan")
        #expect(try context.fetchCount(FetchDescriptor<Category>()) == Seeder.defaultCategories.count)
    }

    @Test func reorderingRewritesSortOrder() throws {
        let context = try TestSupport.makeContext()
        var ordered = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        ordered.move(fromOffsets: IndexSet(integer: 9), toOffset: 0)
        CategoryManager.applyOrder(ordered, in: context)
        let names = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)])).map(\.name)
        #expect(names.first == "Other")
        #expect(names[1] == "Food & Drink")
        #expect(Set(ordered.map(\.sortOrder)).count == ordered.count)
    }

    @Test func deletingACategoryKeepsItsExpensesAndDropsItsRules() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        let expense = TestSupport.addExpense("5", merchant: "Koufu", category: food, date: .now, in: context)
        context.insert(MerchantRule(pattern: "zzz", category: food))
        try context.save()
        context.delete(food)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 1)
        #expect(expense.category == nil)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
    }

    @Test func deletionWording() {
        #expect(CategoryManager.deletionConsequence(expenses: 0, rules: 0) == "No expenses use this category.")
        #expect(CategoryManager.deletionConsequence(expenses: 1, rules: 1)
            == "1 expense will become Uncategorised. 1 merchant rule that points to it will be removed.")
        #expect(CategoryManager.deletionConsequence(expenses: 12, rules: 3)
            == "12 expenses will become Uncategorised. 3 merchant rules that point to it will be removed.")
        #expect(CardsView.deletionConsequence(payments: 2).hasPrefix("Its 2 payments are kept"))
    }

    @Test func everyOfferedSymbolExists() {
        for symbol in SymbolPicker.symbols + Seeder.defaultCategories.map(\.symbol) {
            #expect(UIImage(systemName: symbol) != nil, "Missing SF Symbol: \(symbol)")
        }
        #expect(Set(SymbolPicker.symbols).count == SymbolPicker.symbols.count)
        for item in Seeder.defaultCategories { #expect(SymbolPicker.symbols.contains(item.symbol)) }
    }
}

@MainActor
struct MerchantRuleManagerTests {
    @Test func addingARuleAffectsNewCaptures() throws {
        let context = try TestSupport.makeContext()
        let health = try TestSupport.category("Health", in: context)
        MerchantRuleManager.save(pattern: "  Happy Paws VET ", category: health, editing: nil, in: context)
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())
        #expect(rules.map(\.pattern) == ["happy paws vet"])
        #expect(try Categorizer.category(for: "Happy Paws Vet Clinic", in: context)?.name == "Health")
    }

    @Test func aRepeatedPatternUpdatesInsteadOfDuplicating() throws {
        let context = try TestSupport.makeContext()
        let health = try TestSupport.category("Health", in: context)
        let shopping = try TestSupport.category("Shopping", in: context)
        MerchantRuleManager.save(pattern: "guardian", category: health, editing: nil, in: context)
        MerchantRuleManager.save(pattern: "Guardian", category: shopping, editing: nil, in: context)
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())
        #expect(rules.count == 1)
        #expect(rules.first?.category?.name == "Shopping")
    }

    @Test func renamingOntoAnotherRuleReplacesIt() throws {
        let context = try TestSupport.makeContext()
        let health = try TestSupport.category("Health", in: context)
        let shopping = try TestSupport.category("Shopping", in: context)
        MerchantRuleManager.save(pattern: "alpha", category: health, editing: nil, in: context)
        let beta = try #require(MerchantRuleManager.save(pattern: "beta", category: shopping, editing: nil, in: context))
        MerchantRuleManager.save(pattern: "alpha", category: shopping, editing: beta, in: context)
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())
        #expect(rules.count == 1)
        #expect(rules.first?.pattern == "alpha")
        #expect(rules.first?.category?.name == "Shopping")
    }

    @Test func emptyPatternsAreRefused() throws {
        let context = try TestSupport.makeContext()
        let health = try TestSupport.category("Health", in: context)
        #expect(MerchantRuleManager.save(pattern: "   ", category: health, editing: nil, in: context) == nil)
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
    }
}
