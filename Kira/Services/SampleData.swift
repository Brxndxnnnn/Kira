#if DEBUG
import Foundation
import SwiftData

/// Deterministic sample data for SwiftUI previews, tests and the
/// `-sampleData` launch argument. Never compiled into release builds.
enum SampleData {
    /// A populated in-memory container shared by all previews.
    static let previewContainer: ModelContainer = makeContainer(populated: true)

    /// Seeded categories but no expenses, for empty-state previews.
    static let emptyContainer: ModelContainer = makeContainer(populated: false)

    static func makeContainer(populated: Bool, now: Date = .now) -> ModelContainer {
        do {
            let container = try KiraStore.makeContainer(inMemory: true)
            try Seeder.ensureDefaults(in: container.mainContext)
            if populated { try populate(container.mainContext, now: now) }
            return container
        } catch {
            fatalError("Sample container failed: \(error)")
        }
    }

    private struct Merchant {
        let name: String
        let category: String
        let low: Int   // cents
        let high: Int  // cents
    }

    private static let merchants: [Merchant] = [
        .init(name: "Toast Box", category: "Food & Drink", low: 480, high: 1250),
        .init(name: "Ya Kun Kaya Toast", category: "Food & Drink", low: 560, high: 980),
        .init(name: "Din Tai Fung", category: "Food & Drink", low: 3200, high: 8600),
        .init(name: "Koufu", category: "Food & Drink", low: 450, high: 900),
        .init(name: "Starbucks", category: "Food & Drink", low: 690, high: 1480),
        .init(name: "NTUC FairPrice", category: "Groceries", low: 1200, high: 9800),
        .init(name: "Sheng Siong", category: "Groceries", low: 900, high: 6400),
        .init(name: "Cold Storage", category: "Groceries", low: 1500, high: 7200),
        .init(name: "Grab", category: "Transport", low: 850, high: 3200),
        .init(name: "Bus/MRT", category: "Transport", low: 109, high: 247),
        .init(name: "Gojek", category: "Transport", low: 900, high: 2600),
        .init(name: "Uniqlo", category: "Shopping", low: 1990, high: 12900),
        .init(name: "Shopee", category: "Shopping", low: 600, high: 8900),
        .init(name: "Don Don Donki", category: "Shopping", low: 800, high: 5600),
        .init(name: "Singtel", category: "Bills & Utilities", low: 4590, high: 4590),
        .init(name: "SP Services", category: "Bills & Utilities", low: 8740, high: 13260),
        .init(name: "Guardian", category: "Health", low: 690, high: 4200),
        .init(name: "Golden Village", category: "Entertainment", low: 1100, high: 3000),
        .init(name: "Watsons", category: "Personal Care", low: 590, high: 3800),
    ]

    static func populate(_ context: ModelContext, now: Date = .now, calendar: Calendar = .current) throws {
        let categories = try context.fetch(FetchDescriptor<Category>())
        let byName = Dictionary(uniqueKeysWithValues: categories.map { ($0.name, $0) })

        let cards = [
            Card(name: "DBS Altitude Visa", nickname: "Altitude", colorHex: Palette.slate),
            Card(name: "OCBC 365 Credit Card", nickname: nil, colorHex: Palette.red),
            Card(name: "Trust Link Card", nickname: "Trust", colorHex: Palette.indigo),
        ]
        cards.forEach(context.insert)

        var generator = SeededGenerator(seed: 20_260_104)
        let startOfToday = calendar.startOfDay(for: now)

        // Roughly two months of history, denser on recent days.
        for dayOffset in 0..<62 {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: startOfToday) else { continue }
            let count = Int.random(in: dayOffset == 0 ? 2...3 : 0...3, using: &generator)
            for _ in 0..<count {
                let merchant = merchants.randomElement(using: &generator)!
                let cents = Int.random(in: merchant.low...merchant.high, using: &generator)
                let minutes = Int.random(in: (8 * 60)...(22 * 60), using: &generator)
                var date = calendar.date(byAdding: .minute, value: minutes, to: day) ?? day
                if date > now { date = now.addingTimeInterval(-Double(Int.random(in: 60...3600, using: &generator))) }
                let card = Int.random(in: 0...9, using: &generator) < 8 ? cards.randomElement(using: &generator) : nil
                let expense = Expense(
                    amount: Decimal(cents) / 100,
                    merchant: merchant.name,
                    rawMerchant: card == nil ? nil : merchant.name.uppercased() + " SINGAPORE SG",
                    category: byName[merchant.category],
                    card: card,
                    date: date,
                    source: card == nil ? .manual : .applePay
                )
                context.insert(expense)
                if let card, (card.lastUsedAt ?? .distantPast) < date { card.lastUsedAt = date }
            }
        }

        // A foreign-currency purchase and two entries that need attention.
        context.insert(Expense(
            amount: Decimal(string: "19.99")!, currencyCode: "USD", merchant: "Apple.com",
            rawMerchant: "APPLE.COM/BILL", category: byName["Entertainment"], card: cards[0],
            date: now.addingTimeInterval(-86_400 * 2), source: .applePay
        ))
        context.insert(Expense(
            amount: 0, merchant: "Hawker Chan", rawMerchant: "HAWKER CHAN 0123",
            card: cards[1], date: now.addingTimeInterval(-5_400), source: .applePay,
            status: .needsReview, rawInput: #"merchant="HAWKER CHAN 0123" | amount="" | card="OCBC 365 Credit Card""#
        ))
        context.insert(Expense(
            amount: Decimal(string: "42.80")!, merchant: "", rawMerchant: nil,
            card: cards[2], date: now.addingTimeInterval(-86_400), source: .applePay,
            status: .needsReview, rawInput: #"merchant=" " | amount="S$42.80" | card="Trust Link Card""#
        ))

        // Transfers, as the Notification automation logs them: one waiting for
        // "what was it for?", one paid back, and a PayLah! transfer missing its amount.
        let account = Card(name: "DBS A/C 1234", colorHex: Palette.red)
        let payLah = Card(name: "PayLah!", colorHex: Palette.slate)
        [account, payLah].forEach(context.insert)
        let dinner = Expense(
            amount: 45, merchant: "Tan Ah Kow", card: account, date: now.addingTimeInterval(-7_200), source: .payNow
        )
        dinner.needsCategory = true
        context.insert(dinner)
        context.insert(Expense(
            amount: 15, merchant: "Lim Mei Ling", card: account, date: now.addingTimeInterval(-3_000),
            source: .payNow, kind: .received
        ))
        let payLahTransfer = Expense(
            amount: 0, merchant: RawCapture.payLahTransferName, card: payLah, date: now.addingTimeInterval(-1_800),
            source: .payLah, status: .needsReview
        )
        payLahTransfer.needsCategory = true
        context.insert(payLahTransfer)
        // A second QR payment soon after, so Review shows amounts asked for in turn.
        let payLahScanAndPay = Expense(
            amount: 0, merchant: RawCapture.payLahTransferName, card: payLah, date: now.addingTimeInterval(-1_200),
            source: .payLah, status: .needsReview
        )
        payLahScanAndPay.needsCategory = true
        context.insert(payLahScanAndPay)

        // A dinner split four ways: one friend paid in cash, Mei Ling's PayNow
        // above is waiting to be linked, and one hasn't paid.
        let dinnerOut = Expense(
            amount: 60, merchant: "Jumbo Seafood", rawMerchant: "JUMBO SEAFOOD SINGAPORE SG",
            category: byName["Food & Drink"], card: cards[0], date: now.addingTimeInterval(-600), source: .applePay
        )
        context.insert(dinnerOut)
        for (index, name) in ["", "Mei Ling", "Wei Jie", "Aisha"].enumerated() {
            let share = SplitShare(name: name, amount: 15, order: index)
            context.insert(share)
            share.expense = dinnerOut
            if name == "Wei Jie" { share.paidInCash = true; share.paidAt = now }
        }

        // Rules as Kira would have learned them from category corrections.
        context.insert(MerchantRule(pattern: "don don donki", category: byName["Groceries"]))
        context.insert(MerchantRule(pattern: "happy paws vet", category: byName["Health"]))
        context.insert(MerchantRule(pattern: "apple.com", category: byName["Entertainment"]))

        try context.save()
    }

    /// Any expense from the preview container, for single-item previews.
    static var anyExpense: Expense {
        var descriptor = FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        return try! previewContainer.mainContext.fetch(descriptor)[0]
    }
}

/// SplitMix64: small, fast and deterministic, so sample data is stable between runs.
nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
#endif
