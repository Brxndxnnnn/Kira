import Foundation
import SwiftData

/// A copy of everything Kira has recorded, in one file the user keeps: the way
/// to move to a new iPhone, or to a new install, without an account.
///
/// Unlike the CSV export, which is for spreadsheets, a backup keeps what a
/// spreadsheet can't: categories with their icons and order, cards with their
/// colours and nicknames, merchant rules, split bills and who has paid back.
/// Records refer to each other by their position in the file.
///
/// Amounts are written as text and dates as Foundation's own numbers, so
/// nothing is lost on the way back in.
nonisolated struct KiraBackup: Codable, Equatable, Sendable {
    /// Raised when the format changes in a way older versions can't read.
    static let currentFormat = 1

    var format: Int = currentFormat
    var createdAt: Date
    /// The Kira version that wrote it, for support.
    var appVersion: String
    var categories: [CategoryRecord]
    var cards: [CardRecord]
    var rules: [RuleRecord]
    var expenses: [ExpenseRecord]

    struct CategoryRecord: Codable, Equatable, Sendable {
        var name: String
        var symbol: String
        var colorHex: String
        var sortOrder: Int
    }

    struct CardRecord: Codable, Equatable, Sendable {
        var name: String
        var nickname: String?
        var colorHex: String
        var lastUsedAt: Date?
    }

    struct RuleRecord: Codable, Equatable, Sendable {
        var pattern: String
        /// Index into `categories`.
        var category: Int?
        var createdAt: Date
        var forTransfers: Bool
    }

    struct ExpenseRecord: Codable, Equatable, Sendable {
        var amount: String
        var currencyCode: String
        var merchant: String
        var rawMerchant: String?
        /// Index into `categories`.
        var category: Int?
        /// Index into `cards`.
        var card: Int?
        var date: Date
        var source: String
        var status: String
        var note: String
        var rawInput: String?
        var createdAt: Date
        var kind: String
        var needsCategory: Bool
        var categoryIsManual: Bool
        var alsoReportedBy: String?
        var splitIsEven: Bool
        var shares: [ShareRecord]
    }

    struct ShareRecord: Codable, Equatable, Sendable {
        var name: String
        var amount: String
        var order: Int
        var paidInCash: Bool
        var paidAt: Date?
        /// Index into `expenses`: the money received that paid this share back.
        var payment: Int?
    }

    /// What a backup holds, to show before restoring it.
    var paymentCount: Int { expenses.count }
    var dateRange: ClosedRange<Date>? {
        guard let first = expenses.map(\.date).min(), let last = expenses.map(\.date).max() else { return nil }
        return first...last
    }
}

nonisolated extension KiraBackup {
    enum ReadError: LocalizedError, Equatable {
        case notABackup
        case newerFormat
        case broken

        var errorDescription: String? {
            switch self {
            case .notABackup: "This file isn't a Kira backup. Choose a file made with Back Up Data."
            case .newerFormat: "This backup was made by a newer version of Kira. Update Kira, then try again."
            case .broken: "This backup is incomplete or damaged, so nothing was changed."
            }
        }
    }

    // MARK: Encoding

    /// Dates stay in Foundation's own form, seconds since 2001, so they come
    /// back to the exact fraction of a second; amounts are text for the same reason.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder { JSONDecoder() }

    func data() throws -> Data { try Self.encoder().encode(self) }

    /// Reads a backup file, checking that every reference in it points somewhere.
    static func read(_ data: Data) throws -> KiraBackup {
        struct Header: Decodable { var format: Int? }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), let format = header.format else {
            throw ReadError.notABackup
        }
        guard format <= currentFormat else { throw ReadError.newerFormat }
        guard let backup = try? decoder().decode(KiraBackup.self, from: data), backup.isConsistent else {
            throw ReadError.broken
        }
        return backup
    }

    private var isConsistent: Bool {
        func inRange(_ index: Int?, _ count: Int) -> Bool { index.map { (0..<count).contains($0) } ?? true }
        return rules.allSatisfy { inRange($0.category, categories.count) }
            && expenses.allSatisfy { expense in
                inRange(expense.category, categories.count)
                    && inRange(expense.card, cards.count)
                    && Self.decimal(expense.amount) != nil
                    && expense.shares.allSatisfy { inRange($0.payment, expenses.count) && Self.decimal($0.amount) != nil }
            }
    }

    static func text(_ amount: Decimal) -> String {
        NSDecimalNumber(decimal: amount).description(withLocale: Locale(identifier: "en_US_POSIX"))
    }

    static func decimal(_ text: String) -> Decimal? {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }
}

// MARK: - Making and restoring

@MainActor
enum BackupService {
    /// Everything in the store, as a backup.
    static func make(from context: ModelContext, now: Date = .now, appVersion: String = AppVersion.display) throws -> KiraBackup {
        let categories = try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\.sortOrder)]))
        let cards = try context.fetch(FetchDescriptor<Card>(sortBy: [SortDescriptor(\.name)]))
        let rules = try context.fetch(FetchDescriptor<MerchantRule>(sortBy: [SortDescriptor(\.createdAt)]))
        let expenses = try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date)]))

        let categoryIndex = Dictionary(uniqueKeysWithValues: categories.enumerated().map { (ObjectIdentifier($1), $0) })
        let cardIndex = Dictionary(uniqueKeysWithValues: cards.enumerated().map { (ObjectIdentifier($1), $0) })
        let expenseIndex = Dictionary(uniqueKeysWithValues: expenses.enumerated().map { (ObjectIdentifier($1), $0) })

        return KiraBackup(
            createdAt: now,
            appVersion: appVersion,
            categories: categories.map {
                .init(name: $0.name, symbol: $0.symbol, colorHex: $0.colorHex, sortOrder: $0.sortOrder)
            },
            cards: cards.map {
                .init(name: $0.name, nickname: $0.nickname, colorHex: $0.colorHex, lastUsedAt: $0.lastUsedAt)
            },
            rules: rules.map {
                .init(pattern: $0.pattern, category: $0.category.flatMap { categoryIndex[ObjectIdentifier($0)] },
                      createdAt: $0.createdAt, forTransfers: $0.forTransfers)
            },
            expenses: expenses.map { expense in
                .init(
                    amount: KiraBackup.text(expense.amount),
                    currencyCode: expense.currencyCode,
                    merchant: expense.merchant,
                    rawMerchant: expense.rawMerchant,
                    category: expense.category.flatMap { categoryIndex[ObjectIdentifier($0)] },
                    card: expense.card.flatMap { cardIndex[ObjectIdentifier($0)] },
                    date: expense.date,
                    source: expense.sourceRaw,
                    status: expense.statusRaw,
                    note: expense.note,
                    rawInput: expense.rawInput,
                    createdAt: expense.createdAt,
                    kind: expense.kindRaw,
                    needsCategory: expense.needsCategory,
                    categoryIsManual: expense.categoryIsManual,
                    alsoReportedBy: expense.alsoReportedBy,
                    splitIsEven: expense.splitIsEven,
                    shares: expense.sortedShares.map { share in
                        .init(name: share.name, amount: KiraBackup.text(share.amount), order: share.order,
                              paidInCash: share.paidInCash, paidAt: share.paidAt,
                              payment: share.payment.flatMap { expenseIndex[ObjectIdentifier($0)] })
                    }
                )
            }
        )
    }

    /// Replaces everything in the store with the backup's contents. Checked
    /// in full before anything is deleted, so a bad file changes nothing.
    static func restore(_ backup: KiraBackup, into context: ModelContext) throws {
        let backup = try KiraBackup.read(backup.data())

        try context.fetch(FetchDescriptor<SplitShare>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Expense>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<MerchantRule>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Card>()).forEach(context.delete)
        try context.fetch(FetchDescriptor<Category>()).forEach(context.delete)

        let categories = backup.categories.map {
            Category(name: $0.name, symbol: $0.symbol, colorHex: $0.colorHex, sortOrder: $0.sortOrder)
        }
        categories.forEach(context.insert)
        let cards = backup.cards.map {
            Card(name: $0.name, nickname: $0.nickname, colorHex: $0.colorHex, lastUsedAt: $0.lastUsedAt)
        }
        cards.forEach(context.insert)

        for record in backup.rules {
            let rule = MerchantRule(pattern: record.pattern, category: record.category.map { categories[$0] })
            rule.createdAt = record.createdAt
            rule.forTransfers = record.forTransfers
            context.insert(rule)
        }

        let expenses = backup.expenses.map { record in
            let expense = Expense(
                amount: KiraBackup.decimal(record.amount) ?? 0,
                currencyCode: record.currencyCode,
                merchant: record.merchant,
                rawMerchant: record.rawMerchant,
                category: record.category.map { categories[$0] },
                card: record.card.map { cards[$0] },
                date: record.date,
                source: ExpenseSource(rawValue: record.source),
                status: ExpenseStatus(rawValue: record.status) ?? .confirmed,
                note: record.note,
                rawInput: record.rawInput,
                kind: ExpenseKind(rawValue: record.kind) ?? .spent
            )
            expense.createdAt = record.createdAt
            expense.needsCategory = record.needsCategory
            expense.categoryIsManual = record.categoryIsManual
            expense.alsoReportedBy = record.alsoReportedBy
            expense.splitIsEven = record.splitIsEven
            context.insert(expense)
            return expense
        }
        // Shares last, once every payment they can point to exists.
        for (record, expense) in zip(backup.expenses, expenses) {
            for item in record.shares {
                let share = SplitShare(name: item.name, amount: KiraBackup.decimal(item.amount) ?? 0, order: item.order)
                share.paidInCash = item.paidInCash
                share.paidAt = item.paidAt
                context.insert(share)
                share.expense = expense
                share.payment = item.payment.map { expenses[$0] }
            }
        }

        try context.save()
        // A backup with no categories at all still leaves the defaults to pick from.
        try Seeder.ensureDefaults(in: context)
    }

    // MARK: Files

    /// Writes the backup where the share sheet can pick it up, replacing any earlier one.
    static func write(from context: ModelContext, now: Date = .now) throws -> CSVExporter.Export {
        let backup = try make(from: context, now: now)
        CSVExporter.removeExportedFiles()
        try FileManager.default.createDirectory(at: CSVExporter.exportDirectory, withIntermediateDirectories: true)
        let url = CSVExporter.exportDirectory.appending(path: fileName(now: now))
        try backup.data().write(to: url, options: [.atomic, .completeFileProtection])
        return CSVExporter.Export(url: url, expenseCount: backup.paymentCount, kind: .backup)
    }

    static func fileName(now: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Kira Backup %04d-%02d-%02d.json", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Reads a file the user picked in Files, which may sit outside Kira's sandbox.
    nonisolated static func read(fileAt url: URL) throws -> KiraBackup {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try KiraBackup.read(Data(contentsOf: url))
    }
}
