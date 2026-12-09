import Foundation
import SwiftData

/// Turns expenses into a CSV file the user can take anywhere.
///
/// The format follows RFC 4180: comma separated, CRLF line endings, fields
/// quoted when they contain a comma, quote or line break. Dates are written in
/// the device's time zone as separate date and time columns, which spreadsheet
/// apps read reliably. Amounts are plain decimals with a full stop.
nonisolated enum CSVExporter {
    /// One line of the export, already reduced to plain values.
    struct Row: Equatable, Sendable {
        var date: Date
        var merchant: String
        /// Nil when the amount was never read (an unresolved needs-review capture).
        var amount: Decimal?
        var currencyCode: String
        var category: String
        var card: String
        var source: String
        var status: String
        var note: String
        var originalMerchant: String
        /// "Spent" or "Received". Last, so columns people already rely on keep their place.
        var type: String = "Spent"
    }

    static let header = [
        "Date", "Time", "Merchant", "Amount", "Currency", "Category", "Card", "Source", "Status", "Note",
        "Original Merchant", "Type",
    ]

    static func csv(rows: [Row], timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var lines = [header.joined(separator: ",")]
        for row in rows {
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: row.date)
            let fields = [
                String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0),
                String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0),
                escape(text: row.merchant),
                row.amount.map { plain($0, currency: row.currencyCode) } ?? "",
                escape(row.currencyCode),
                escape(text: row.category),
                escape(text: row.card),
                escape(row.source),
                escape(row.status),
                escape(text: row.note),
                escape(text: row.originalMerchant),
                escape(row.type),
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes a field when the format requires it.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Escapes free text that came from outside Kira (merchant names, notes).
    /// A spreadsheet treats a cell starting with = + - or @ as a formula, so
    /// such text gets a leading apostrophe, which spreadsheets show as plain text.
    static func escape(text: String) -> String {
        var value = text
        if let first = value.first, "=+-@\t\r".contains(first) { value = "'" + value }
        return escape(value)
    }

    /// Locale-independent decimal text with the currency's usual number of
    /// decimal places ("12.50" for SGD, "1200" for JPY). Extra precision is kept, never rounded away.
    static func plain(_ amount: Decimal, currency: String = Money.homeCurrency) -> String {
        var text = NSDecimalNumber(decimal: amount).description(withLocale: Locale(identifier: "en_US_POSIX"))
        let wanted = fractionDigits(for: currency)
        let present = text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
        guard present < wanted else { return text }
        if present == 0 { text += "." }
        return text + String(repeating: "0", count: wanted - present)
    }

    static func fractionDigits(for currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    static func fileName(now: Date = .now, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Kira Expenses %04d-%02d-%02d.csv", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Where export files are written before sharing. Emptied before each export and on erase.
    static var exportDirectory: URL {
        URL.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
    }

    static func removeExportedFiles() {
        try? FileManager.default.removeItem(at: exportDirectory)
    }
}

extension CSVExporter {
    /// A finished export, ready to share.
    struct Export: Identifiable, Equatable {
        enum Kind { case csv, backup }
        let url: URL
        let expenseCount: Int
        var kind: Kind = .csv
        var id: URL { url }
    }

    @MainActor
    static func row(for expense: Expense) -> Row {
        Row(
            date: expense.date,
            merchant: expense.merchant,
            amount: expense.needsReview && expense.amount == 0 ? nil : expense.amount,
            currencyCode: expense.currencyCode,
            category: expense.category?.name ?? "",
            card: expense.card?.displayName ?? "",
            source: expense.source.label,
            status: expense.needsReview ? "Needs review" : "Confirmed",
            note: expense.note,
            originalMerchant: expense.rawMerchant ?? "",
            type: expense.isReceived ? "Received" : "Spent"
        )
    }

    /// Writes every expense, newest first, to a file in the temporary directory.
    @MainActor
    static func export(from context: ModelContext, now: Date = .now) throws -> Export {
        let expenses = try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        let text = csv(rows: expenses.map(row(for:)))

        removeExportedFiles()
        try FileManager.default.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
        let url = exportDirectory.appending(path: fileName(now: now))
        // A byte-order mark makes Excel read the file as UTF-8 rather than guessing.
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(text.utf8))
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return Export(url: url, expenseCount: expenses.count)
    }
}
