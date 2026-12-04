import Foundation
import SwiftData
import Testing
@testable import Kira

struct MerchantCleanerTests {
    @Test(arguments: [
        // Location tags and store codes
        ("TOAST BOX SINGAPORE SG", "Toast Box"),
        ("TOAST BOX 0123 SINGAPORE SG", "Toast Box"),
        ("TOAST BOX - 313 SOMERSET SINGAPORE SG", "Toast Box - 313 Somerset"),
        ("YA KUN KAYA TOAST SGP", "Ya Kun Kaya Toast"),
        ("KOUFU PTE LTD SINGAPORE", "Koufu"),
        ("SHENG SIONG SUPERMARKET PTE. LTD.", "Sheng Siong Supermarket"),
        ("UNIQLO #04-12 SINGAPORE SG", "Uniqlo"),
        ("COLD STORAGE 4521", "Cold Storage"),
        ("STARBUCKS A12345", "Starbucks"),
        // Whitespace
        ("  toast   box  ", "Toast Box"),
        ("DIN TAI FUNG\nSINGAPORE", "Din Tai Fung"),
        // Initialisms and brands
        ("NTUC FAIRPRICE", "NTUC FairPrice"),
        ("KFC SINGAPORE SG", "KFC"),
        ("DBS BANK LTD", "DBS Bank"),
        ("OCBC", "OCBC"),
        ("SMRT TRAINS", "SMRT Trains"),
        ("MCDONALD'S", "McDonald's"),
        ("MCDONALDS 1234 SINGAPORE SG", "McDonald's"),
        ("7-ELEVEN 0456 SINGAPORE", "7-Eleven"),
        ("BUS/MRT", "Bus/MRT"),
        ("IKEA TAMPINES", "IKEA Tampines"),
        ("H&M", "H&M"),
        ("BOOK-A-TABLE", "Book-A-Table"),
        // Small words
        ("THE COFFEE BEAN AND TEA LEAF", "The Coffee Bean and Tea Leaf"),
        ("GARDENS BY THE BAY", "Gardens by the Bay"),
        // Processor prefixes
        ("SQ *BLUE BOTTLE COFFEE", "Blue Bottle Coffee"),
        ("TST* NYLON COFFEE ROASTERS", "Nylon Coffee Roasters"),
        ("PAYPAL *SPOTIFY", "Spotify"),
        ("GRAB*A-12345XY SINGAPORE SG", "Grab"),
        ("SHOPEE*ORDER 998877", "Shopee"),
        // Web addresses
        ("APPLE.COM/BILL", "Apple.com/bill"),
        ("NETFLIX.COM", "Netflix.com"),
        // Already well formed: leave alone
        ("Toast Box", "Toast Box"),
        ("iHerb", "iHerb"),
        ("FairPrice Finest", "FairPrice Finest"),
        // Names that merely contain a location word keep it
        ("SINGAPORE AIRLINES", "Singapore Airlines"),
        ("SINGAPORE ZOO", "Singapore Zoo"),
        ("SINGAPORE", "Singapore"),
        ("SG", "SG"),
        // Numbers that are part of the name
        ("7-ELEVEN", "7-Eleven"),
        ("TERMINAL 3", "Terminal 3"),
    ])
    func cleans(_ raw: String, _ expected: String) {
        #expect(MerchantCleaner.clean(raw) == expected)
    }

    @Test func emptyAndMissingBecomeEmpty() {
        #expect(MerchantCleaner.clean(nil) == "")
        #expect(MerchantCleaner.clean("") == "")
        #expect(MerchantCleaner.clean("   ") == "")
        #expect(MerchantCleaner.clean(" \n ") == "")
    }

    @Test func neverReturnsEmptyForNonEmptyInput() {
        for raw in ["1234", "#12", "SG SG", "PTE LTD", "*", "**", "SQ *", "0", "."] {
            #expect(!MerchantCleaner.clean(raw).isEmpty, "\"\(raw)\" was cleaned away entirely")
        }
    }

    @Test func isIdempotent() {
        for raw in ["TOAST BOX 0123 SINGAPORE SG", "SQ *BLUE BOTTLE COFFEE", "NTUC FAIRPRICE", "APPLE.COM/BILL"] {
            let once = MerchantCleaner.clean(raw)
            #expect(MerchantCleaner.clean(once) == once)
        }
    }
}

struct CategorizerTests {
    @Test(arguments: [
        ("Toast Box", "Food & Drink"),
        ("Ya Kun Kaya Toast", "Food & Drink"),
        ("McDonald's", "Food & Drink"),
        ("Blue Bottle Coffee", "Food & Drink"),
        ("NTUC FairPrice", "Groceries"),
        ("Sheng Siong Supermarket", "Groceries"),
        ("Grab", "Transport"),
        ("Bus/MRT", "Transport"),
        ("Shell", "Transport"),
        ("Shopee", "Shopping"),
        ("Uniqlo", "Shopping"),
        ("Singtel", "Bills & Utilities"),
        ("SP Services", "Bills & Utilities"),
        ("Guardian", "Health"),
        ("Golden Village", "Entertainment"),
        ("Apple.com/bill", "Entertainment"),
        ("Singapore Airlines", "Travel"),
        ("Scoot", "Travel"),
        ("Watsons", "Personal Care"),
    ])
    func builtInDefaults(_ merchant: String, _ expected: String) {
        #expect(Categorizer.builtInCategoryName(for: merchant) == expected)
    }

    @Test func longestKeywordWins() {
        // "grabfood" (Food & Drink) must beat "grab" (Transport).
        #expect(Categorizer.builtInCategoryName(for: "GrabFood") == "Food & Drink")
        #expect(Categorizer.builtInCategoryName(for: "Grab") == "Transport")
    }

    @Test func keywordsMatchWholeWordsOnly() {
        #expect(Categorizer.builtInCategoryName(for: "Grabber Tools") == nil)
        #expect(Categorizer.builtInCategoryName(for: "Barbara's") == nil, "\"bar\" inside a word is not a bar")
        #expect(Categorizer.builtInCategoryName(for: "Shellfish Traders") == nil)
        #expect(Categorizer.builtInCategoryName(for: "Some Unknown Shop") == nil)
        #expect(Categorizer.builtInCategoryName(for: "") == nil)
    }

    @Test func builtInCategoriesAllExistInTheSeed() throws {
        let seeded = Set(Seeder.defaultCategories.map(\.name))
        for merchant in ["Toast Box", "NTUC", "Grab", "Shopee", "Singtel", "Guardian", "Netflix", "Scoot", "Watsons"] {
            let name = try #require(Categorizer.builtInCategoryName(for: merchant))
            #expect(seeded.contains(name))
        }
    }

    @Test func resolvesBuiltInToAStoredCategory() throws {
        let context = try TestSupport.makeContext()
        #expect(try Categorizer.category(for: "Toast Box", in: context)?.name == "Food & Drink")
        #expect(try Categorizer.category(for: "Some Unknown Shop", in: context) == nil)
        #expect(try Categorizer.category(for: "", in: context) == nil)
    }

    @Test func userRuleBeatsBuiltIn() throws {
        let context = try TestSupport.makeContext()
        let shopping = try TestSupport.category("Shopping", in: context)
        Categorizer.learn(merchant: "Toast Box", category: shopping, in: context)
        try context.save()

        #expect(try Categorizer.category(for: "Toast Box", in: context)?.name == "Shopping")
        #expect(try Categorizer.category(for: "TOAST BOX", in: context)?.name == "Shopping", "rules ignore case")
        #expect(try Categorizer.category(for: "Ya Kun", in: context)?.name == "Food & Drink", "other merchants are unaffected")
    }

    @Test func learningAgainReplacesTheRule() throws {
        let context = try TestSupport.makeContext()
        Categorizer.learn(merchant: "Corner Shop", category: try TestSupport.category("Shopping", in: context), in: context)
        try context.save()
        Categorizer.learn(merchant: " corner shop ", category: try TestSupport.category("Groceries", in: context), in: context)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 1)
        #expect(try Categorizer.category(for: "Corner Shop", in: context)?.name == "Groceries")
    }

    @Test func clearingACategoryForgetsTheRule() throws {
        let context = try TestSupport.makeContext()
        Categorizer.learn(merchant: "Corner Shop", category: try TestSupport.category("Shopping", in: context), in: context)
        try context.save()
        Categorizer.learn(merchant: "Corner Shop", category: nil, in: context)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
        #expect(try Categorizer.category(for: "Corner Shop", in: context) == nil)
    }

    @Test func doesNotLearnFromBlankMerchants() throws {
        let context = try TestSupport.makeContext()
        let shopping = try TestSupport.category("Shopping", in: context)
        Categorizer.learn(merchant: "  ", category: shopping, in: context)
        Categorizer.learn(merchant: "Unknown merchant", category: shopping, in: context)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<MerchantRule>()) == 0)
    }

    @Test func mostSpecificUserRuleWins() throws {
        let context = try TestSupport.makeContext()
        context.insert(MerchantRule(pattern: "fairprice", category: try TestSupport.category("Groceries", in: context)))
        context.insert(MerchantRule(pattern: "fairprice xpress", category: try TestSupport.category("Transport", in: context)))
        try context.save()

        #expect(try Categorizer.category(for: "NTUC FairPrice Xpress", in: context)?.name == "Transport")
        #expect(try Categorizer.category(for: "NTUC FairPrice Finest", in: context)?.name == "Groceries")
    }

    @Test func correctingACategoryInTheAppTeachesARule() throws {
        let context = try TestSupport.makeContext()
        let expense = TestSupport.addExpense("5", merchant: "Corner Shop", date: .now, in: context)
        ExpenseEditor.setCategory(try TestSupport.category("Groceries", in: context), for: expense, in: context)

        #expect(expense.category?.name == "Groceries")
        #expect(try Categorizer.category(for: "Corner Shop", in: context)?.name == "Groceries")
    }

    @Test func editorLearnsOnlyFromDeliberateChoices() throws {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)

        // New expense with a typed merchant and a chosen category: learned.
        let fresh = ExpenseEditorViewModel()
        fresh.entry.append(digit: 5)
        fresh.merchant = "Uncle Lim Stall"
        fresh.category = food
        fresh.save(in: context)
        #expect(try Categorizer.category(for: "Uncle Lim Stall", in: context)?.name == "Food & Drink")

        // Editing only the amount of an expense must not create a rule for it.
        let other = TestSupport.addExpense("5", merchant: "Mystery Mart", category: food, date: .now, in: context)
        try context.save()
        let edit = ExpenseEditorViewModel(editing: other)
        edit.entry.append(digit: 1)
        edit.save(in: context)
        #expect(try context.fetch(FetchDescriptor<MerchantRule>()).map(\.pattern) == ["uncle lim stall"])
    }
}
