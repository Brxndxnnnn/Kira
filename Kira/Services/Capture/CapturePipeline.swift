import Foundation
import SwiftData

/// What a capture source hands to Kira: unprocessed text, exactly as received.
/// Every source (the Wallet automation today; notifications, SMS or email
/// later) builds one of these and passes it to `CapturePipeline.ingest`.
nonisolated struct RawCapture: Codable, Equatable, Sendable {
    /// `ExpenseSource.rawValue`.
    var source: String
    var merchant: String?
    var amount: String?
    var card: String?
    var date: Date = .now
    var note: String = ""

    /// For sources that already have structured values (Siri, manual shortcuts):
    /// when set, these are used instead of parsing `amount` text.
    var presetAmount: Decimal?
    var presetCurrencyCode: String?
    /// Category chosen explicitly by the user; skips auto-categorisation.
    var presetCategoryName: String?
    /// `ExpenseKind.rawValue`; nil means money spent. Optional so journal
    /// entries written before money in existed still decode.
    var kind: String?
    /// The source's own verbatim record, when it isn't merchant, amount and card
    /// (a notification's title, subtitle and body).
    var rawText: String?

    /// Whether a Wallet tap passed anything at all. In a shortcut with both triggers
    /// (a notification or a card tap, iOS 27), every run does both of Kira's actions,
    /// and the one for the trigger that didn't fire gets nothing. A real tap always
    /// names at least the card.
    var hasTransactionDetails: Bool {
        [merchant, amount, card].contains { !($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    init(source: ExpenseSource, merchant: String? = nil, amount: String? = nil, card: String? = nil, date: Date = .now) {
        self.source = source.rawValue
        self.merchant = merchant
        self.amount = amount
        self.card = card
        self.date = date
    }

    /// Verbatim record of what arrived, stored on the expense for review and debugging.
    var rawInput: String {
        if let rawText { return rawText }
        func show(_ value: String?) -> String { value.map { "\"\($0)\"" } ?? "<none>" }
        var text = "merchant=\(show(merchant)) | amount=\(show(amount)) | card=\(show(card))"
        if let presetAmount { text += " | value=\(presetAmount) \(presetCurrencyCode ?? "")" }
        return text
    }
}

enum CaptureOutcome: Equatable {
    /// Saved as a confirmed expense.
    case logged
    /// Saved, but the amount or merchant could not be read.
    case needsReview
    /// Matched an expense captured moments ago; nothing new was saved.
    case duplicate
}

struct CaptureResult {
    let expense: Expense
    let outcome: CaptureOutcome

    /// Short spoken/displayed confirmation, e.g. "Logged $12.50 at Toast Box".
    var dialog: String {
        switch outcome {
        case .logged where expense.isReceived:
            "Logged \(expense.formattedAmount) received from \(expense.displayMerchant)"
        case .logged:
            "Logged \(expense.formattedAmount) at \(expense.displayMerchant)"
        case .duplicate:
            "Already logged \(expense.formattedAmount) at \(expense.displayMerchant)"
        case .needsReview:
            "Saved a payment to review in Kira"
        }
    }
}

/// The shared path from "something was captured" to "an expense is saved":
/// parse the amount, clean the merchant, find or create the card, categorise,
/// guard against duplicates, and fall back to `needsReview` instead of ever
/// dropping a transaction.
struct CapturePipeline {
    /// Two captures from the same source with the same card, amount and merchant
    /// this close together are one payment reported twice (an automation firing
    /// again). Kept short so two real purchases of the same thing a minute apart,
    /// say two kopis, stay two. Bank notifications carry the bank's own minute, so
    /// a repeated one has the very same time.
    var duplicateWindow: TimeInterval = 10
    /// A tap is reported by both the Wallet trigger and Wallet's notification,
    /// which may name the merchant differently and arrive a little apart. The
    /// same amount from the other of the two within this window is that payment.
    var applePayPairWindow: TimeInterval = 5 * 60
    var homeCurrency = Money.homeCurrency

    @discardableResult
    func ingest(_ capture: RawCapture, in context: ModelContext) throws -> CaptureResult {
        try Seeder.ensureDefaults(in: context)

        let parsed: ParsedAmount? = if let preset = capture.presetAmount {
            ParsedAmount(amount: preset, currencyCode: capture.presetCurrencyCode ?? homeCurrency, currencyWasExplicit: true)
        } else {
            AmountParser.parse(capture.amount, homeCurrency: homeCurrency)
        }
        let merchant = MerchantCleaner.clean(capture.merchant)
        let rawMerchant = capture.merchant?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cardName = capture.card?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // A zero or negative amount is not a payment we can trust (the trigger is
        // known to deliver 0 on occasion), so a person should look at it.
        let amountIsUsable = (parsed?.amount ?? 0) > 0
        let isComplete = amountIsUsable && !merchant.isEmpty

        // Only complete captures can be recognised as duplicates. Two unreadable
        // captures may be two different payments, and losing one is worse than keeping both.
        if isComplete, let parsed,
           let existing = try findDuplicate(of: capture, merchant: merchant, parsed: parsed, cardName: cardName, in: context) {
            return CaptureResult(expense: existing, outcome: .duplicate)
        }

        let kind = capture.kind.flatMap(ExpenseKind.init(rawValue:)) ?? .spent
        let source = ExpenseSource(rawValue: capture.source)
        let card = try findOrCreateCard(named: cardName, usedAt: capture.date, in: context)
        // Money received has no spending category. A transfer out is to a person,
        // and the same person can be paid back for dinner one day and groceries the
        // next, so Kira asks instead of guessing from the name.
        // The one exception: a person the user said to always put in a category.
        let transferRule = kind == .spent && source.isTransfer && capture.presetCategoryName == nil
            ? try Categorizer.transferRule(for: merchant, in: context) : nil
        let asksForCategory = kind == .spent && source.isTransfer && capture.presetCategoryName == nil && transferRule == nil
        let category = kind == .received || asksForCategory ? nil
            : try transferRule ?? resolveCategory(for: capture, merchant: merchant, in: context)

        let expense = Expense(
            amount: parsed?.amount ?? 0,
            currencyCode: parsed?.currencyCode ?? homeCurrency,
            merchant: merchant,
            rawMerchant: rawMerchant?.isEmpty == false ? rawMerchant : nil,
            category: category,
            card: card,
            date: capture.date,
            source: ExpenseSource(rawValue: capture.source),
            status: isComplete ? .confirmed : .needsReview,
            note: capture.note,
            rawInput: capture.rawInput,
            kind: kind
        )
        expense.needsCategory = asksForCategory
        context.insert(expense)
        try context.save()
        return CaptureResult(expense: expense, outcome: isComplete ? .logged : .needsReview)
    }

    private func findDuplicate(
        of capture: RawCapture, merchant: String, parsed: ParsedAmount, cardName: String, in context: ModelContext
    ) throws -> Expense? {
        if let paired = try findApplePayPair(of: capture, parsed: parsed, in: context) {
            paired.alsoReportedBy = capture.source
            try context.save()
            return paired
        }
        let kind = capture.kind ?? ExpenseKind.spent.rawValue
        let lower = capture.date.addingTimeInterval(-duplicateWindow)
        let upper = capture.date.addingTimeInterval(duplicateWindow)
        let source = capture.source
        let candidates = try context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.date >= lower && $0.date <= upper && $0.sourceRaw == source }
        ))
        return candidates.first { candidate in
            candidate.amount == parsed.amount
                && candidate.kindRaw == kind
                && candidate.currencyCode == parsed.currencyCode
                && candidate.merchant.caseInsensitiveCompare(merchant) == .orderedSame
                && (candidate.card?.name ?? "").caseInsensitiveCompare(cardName) == .orderedSame
        }
    }

    /// The same Apple Pay payment already logged by the other Apple Pay source and
    /// not yet matched to a report from this one. Either may arrive first.
    private func findApplePayPair(of capture: RawCapture, parsed: ParsedAmount, in context: ModelContext) throws -> Expense? {
        let source = ExpenseSource(rawValue: capture.source)
        guard source.applePayFamily else { return nil }
        let other = (source == .applePay ? ExpenseSource.applePayNotification : .applePay).rawValue
        let lower = capture.date.addingTimeInterval(-applePayPairWindow)
        let upper = capture.date.addingTimeInterval(applePayPairWindow)
        let candidates = try context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.date >= lower && $0.date <= upper && $0.sourceRaw == other }
        ))
        return candidates
            .filter { $0.alsoReportedBy == nil && $0.amount == parsed.amount && $0.currencyCode == parsed.currencyCode }
            .min { abs($0.date.timeIntervalSince(capture.date)) < abs($1.date.timeIntervalSince(capture.date)) }
    }

    /// Cards are keyed by the name Wallet reports. The first time a name appears a card is created for it.
    private func findOrCreateCard(named name: String, usedAt date: Date, in context: ModelContext) throws -> Card? {
        guard !name.isEmpty else { return nil }
        let cards = try context.fetch(FetchDescriptor<Card>())
        if let card = cards.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            if (card.lastUsedAt ?? .distantPast) < date { card.lastUsedAt = date }
            return card
        }
        let card = Card(name: name, colorHex: Palette.cardColors[cards.count % Palette.cardColors.count], lastUsedAt: date)
        context.insert(card)
        return card
    }

    private func resolveCategory(for capture: RawCapture, merchant: String, in context: ModelContext) throws -> Category? {
        if let name = capture.presetCategoryName {
            return try context.fetch(FetchDescriptor<Category>()).first { $0.name == name }
        }
        return try Categorizer.category(for: merchant, in: context)
    }
}
