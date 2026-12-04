import Foundation
import SwiftData
import Testing
@testable import Kira

// `Category` also exists in the Objective-C runtime; pin the name to Kira's model.
typealias Category = Kira.Category

enum TestSupport {
    /// Fixed calendar so tests do not depend on the machine's time zone.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Singapore")!
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Fresh in-memory store with the default categories installed.
    static func makeContext() throws -> ModelContext {
        let container = try KiraStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        try Seeder.ensureDefaults(in: context)
        return context
    }

    static func category(_ name: String, in context: ModelContext) throws -> Category {
        try #require(try context.fetch(FetchDescriptor<Category>()).first { $0.name == name })
    }

    @discardableResult
    static func addExpense(
        _ amount: String,
        currency: String = "SGD",
        merchant: String = "Shop",
        category: Category? = nil,
        card: Card? = nil,
        date: Date,
        status: ExpenseStatus = .confirmed,
        note: String = "",
        in context: ModelContext
    ) -> Expense {
        let expense = Expense(
            amount: Decimal(string: amount)!, currencyCode: currency, merchant: merchant,
            category: category, card: card, date: date, status: status, note: note
        )
        context.insert(expense)
        return expense
    }
}
