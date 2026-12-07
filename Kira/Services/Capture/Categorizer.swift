import Foundation
import SwiftData

/// Picks a category for a merchant. The user's own rules win; otherwise a
/// built-in list of well-known Singapore merchants and keywords is consulted.
/// Rules are learned whenever the user sets a category by hand.
enum Categorizer {
    static func category(for merchant: String, in context: ModelContext) throws -> Category? {
        let name = MerchantRule.normalize(merchant)
        guard !name.isEmpty else { return nil }

        // User rules: the most specific (longest) matching pattern wins, newest breaking ties.
        let rules = try context.fetch(FetchDescriptor<MerchantRule>())
        let match = rules
            .filter { !$0.forTransfers && !$0.pattern.isEmpty && $0.category != nil && name.contains($0.pattern) }
            .max { ($0.pattern.count, $0.createdAt) < ($1.pattern.count, $1.createdAt) }
        if let category = match?.category { return category }

        guard let builtIn = builtInCategoryName(for: merchant) else { return nil }
        return try context.fetch(FetchDescriptor<Category>()).first { $0.name == builtIn }
    }

    /// The "Always" rule the user made for exactly this person, for transfers:
    /// they go to people, so a merchant rule, a partial match or the built-in
    /// list never applies, only an explicit choice for that name.
    static func transferRule(for merchant: String, in context: ModelContext) throws -> Category? {
        let name = MerchantRule.normalize(merchant)
        guard !name.isEmpty else { return nil }
        return try context.fetch(FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.pattern == name && $0.forTransfers }))
            .max { $0.createdAt < $1.createdAt }?.category
    }

    /// Keeps "always put payments to this person in this category" for transfers.
    static func learnTransferRule(person: String, category: Category, in context: ModelContext) {
        let pattern = MerchantRule.normalize(person)
        guard !pattern.isEmpty else { return }
        let existing = (try? context.fetch(FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.pattern == pattern && $0.forTransfers }))) ?? []
        existing.forEach(context.delete)
        let rule = MerchantRule(pattern: pattern, category: category)
        rule.forTransfers = true
        context.insert(rule)
    }

    /// Undoes "always put payments to this person in this category".
    static func forgetTransferRule(person: String, in context: ModelContext) {
        let pattern = MerchantRule.normalize(person)
        guard !pattern.isEmpty else { return }
        let existing = (try? context.fetch(FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.pattern == pattern && $0.forTransfers }))) ?? []
        existing.forEach(context.delete)
    }

    /// Once, after the merchant cleaner learned payment prefixes and aliases:
    /// rewrites rule patterns the way new names are now cleaned, so a rule
    /// learned from "Netsqr 8821 Kopitiam" still matches a new "Kopitiam".
    /// Where two rules end up with the same pattern, the newest is kept.
    static func migrateRulePatterns(in context: ModelContext, defaults: UserDefaults = .standard) {
        let key = "merchantRulesCleaned.v1"
        guard !defaults.bool(forKey: key) else { return }
        let rules = ((try? context.fetch(FetchDescriptor<MerchantRule>())) ?? []).sorted { $0.createdAt > $1.createdAt }
        var kept: Set<String> = []
        for rule in rules {
            let cleaned = MerchantRule.normalize(MerchantCleaner.clean(rule.pattern))
            if !cleaned.isEmpty { rule.pattern = cleaned }
            let identity = "\(rule.forTransfers)|\(rule.pattern)"
            if kept.contains(identity) {
                context.delete(rule)
            } else {
                kept.insert(identity)
            }
        }
        ExpenseEditor.save(context)
        defaults.set(true, forKey: key)
    }

    /// Remembers "this merchant belongs in this category" after a manual choice.
    /// Choosing no category forgets the merchant's rule.
    static func learn(merchant: String, category: Category?, in context: ModelContext) {
        let pattern = MerchantRule.normalize(merchant)
        guard !pattern.isEmpty, pattern != "unknown merchant" else { return }
        let existing = (try? context.fetch(FetchDescriptor<MerchantRule>(predicate: #Predicate { $0.pattern == pattern && !$0.forTransfers }))) ?? []

        guard let category else {
            existing.forEach(context.delete)
            return
        }
        if let rule = existing.first {
            rule.category = category
            rule.createdAt = .now
            existing.dropFirst().forEach(context.delete)
        } else {
            context.insert(MerchantRule(pattern: pattern, category: category))
        }
    }

    // MARK: Built-in knowledge

    /// Default category name for a merchant, or nil. Keywords match whole words,
    /// and the longest matching keyword wins ("grabfood" beats "grab").
    nonisolated static func builtInCategoryName(for merchant: String) -> String? {
        let name = merchant.lowercased()
        var best: (keyword: String, category: String)?
        for (category, keywords) in builtInKeywords {
            for keyword in keywords where keyword.count > (best?.keyword.count ?? 0) && containsWord(name, keyword) {
                best = (keyword, category)
            }
        }
        return best?.category
    }

    private nonisolated static func containsWord(_ text: String, _ word: String) -> Bool {
        var searchStart = text.startIndex
        while let range = text.range(of: word, range: searchStart..<text.endIndex) {
            let boundedBefore = range.lowerBound == text.startIndex
                || !isWordCharacter(text[text.index(before: range.lowerBound)])
            let boundedAfter = range.upperBound == text.endIndex || !isWordCharacter(text[range.upperBound])
            if boundedBefore && boundedAfter { return true }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
    }

    private nonisolated static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// Category names here must match `Seeder.defaultCategories`.
    private nonisolated static let builtInKeywords: [(String, [String])] = [
        ("Food & Drink", [
            "toast box", "ya kun", "kopitiam", "koufu", "food republic", "foodfare", "food junction", "kopi",
            "mcdonald's", "mcdonalds", "kfc", "burger king", "subway", "starbucks", "coffee bean", "luckin",
            "din tai fung", "crystal jade", "paradise", "haidilao", "sushiro", "genki sushi", "saizeriya",
            "old chang kee", "breadtalk", "four leaves", "bengawan solo", "jollibee", "mos burger", "pizza hut",
            "domino's", "nando's", "swensen's", "koi", "liho", "gong cha", "chicha", "playmade", "each a cup",
            "foodpanda", "deliveroo", "grabfood", "cafe", "café", "coffee", "restaurant", "bakery", "bistro",
            "kitchen", "eating house", "hawker", "food court", "bar", "pub", "tea", "noodle", "sushi", "ramen",
        ]),
        ("Groceries", [
            "fairprice", "ntuc", "sheng siong", "cold storage", "giant", "don don donki", "donki", "redmart",
            "prime supermarket", "hao mart", "little farms", "ryan's grocery", "cs fresh", "jasons",
            "meidi-ya", "supermarket", "minimart", "grocer", "7-eleven", "cheers",
        ]),
        ("Transport", [
            "grab", "gojek", "tada", "ryde", "comfortdelgro", "comfort", "cdg", "zig", "smrt", "sbs transit",
            "bus/mrt", "simplygo", "transitlink", "ez-link", "lta", "shell", "esso", "caltex", "spc", "sinopec",
            "parking", "carpark", "getgo", "bluesg", "anywheel", "taxi", "erp",
        ]),
        ("Shopping", [
            "shopee", "lazada", "amazon", "amzn", "taobao", "aliexpress", "temu", "shein", "uniqlo", "zara",
            "h&m", "cotton on", "muji", "ikea", "courts", "harvey norman", "best denki", "challenger", "popular",
            "daiso", "decathlon", "takashimaya", "isetan", "tangs", "metro", "bhg", "mustafa", "nike", "adidas",
            "apple store", "kinokuniya", "miniso", "charles & keith",
        ]),
        ("Bills & Utilities", [
            "singtel", "starhub", "m1", "simba", "circles.life", "giga", "sp services", "sp group", "sp digital",
            "myrepublic", "viewqwest", "city gas", "town council", "iras", "axs", "insurance", "prudential",
            "great eastern", "aia", "income",
        ]),
        ("Health", [
            "guardian", "unity", "pharmacy", "clinic", "polyclinic", "hospital", "dental", "dentist", "medical",
            "raffles medical", "healthway", "parkway", "optical", "tcm", "physio",
        ]),
        ("Entertainment", [
            "golden village", "gv", "shaw theatres", "cathay cineplexes", "netflix", "spotify", "disney+",
            "disney plus", "youtube", "apple.com/bill", "steam", "playstation", "nintendo", "xbox", "sistic",
            "ticketmaster", "karaoke", "ktv", "timezone", "cinema", "universal studios",
        ]),
        ("Travel", [
            "scoot", "singapore airlines", "singaporeair", "jetstar", "airasia", "cathay pacific", "agoda",
            "booking.com", "expedia", "klook", "trip.com", "airbnb", "changi", "hotel", "hostel", "airlines",
            "airways", "kkday",
        ]),
        ("Personal Care", [
            "watsons", "sephora", "salon", "barber", "hair", "spa", "nail", "kcuts", "qb house", "innisfree",
            "the body shop", "massage",
        ]),
    ]
}
