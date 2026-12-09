import Foundation
import SwiftData
import Testing
@testable import Kira

@MainActor
struct BackupTests {
    /// A store with one of everything a backup has to carry.
    private func filledStore() throws -> ModelContext {
        let context = try TestSupport.makeContext()
        let food = try TestSupport.category("Food & Drink", in: context)
        food.symbol = "fork.knife.circle"
        let mine = Category(name: "Hobbies", symbol: "paintpalette", colorHex: "#AA66FF", sortOrder: 20)
        context.insert(mine)
        let card = Card(name: "DBS Altitude Visa", nickname: "Travel card", colorHex: "#112233",
                        lastUsedAt: TestSupport.date(2026, 3, 10))
        context.insert(card)
        let rule = MerchantRule(pattern: "Kopi Corner", category: food)
        rule.forTransfers = true
        context.insert(rule)

        let dinner = TestSupport.addExpense("90.10", merchant: "Hawker Feast", category: food, card: card,
                                            date: TestSupport.date(2026, 3, 10, hour: 19, minute: 42), note: "Team dinner",
                                            in: context)
        dinner.categoryIsManual = true
        dinner.rawMerchant = "HAWKER FEAST PTE LTD"
        let payback = Expense(amount: Decimal(string: "30.03")!, merchant: "Alex", date: TestSupport.date(2026, 3, 11),
                              source: .payNow, kind: .received)
        context.insert(payback)
        let unread = TestSupport.addExpense("0", merchant: "PayLah!", date: TestSupport.date(2026, 3, 12),
                                            status: .needsReview, in: context)
        unread.rawInput = "PayLah! payment"
        unread.needsCategory = true
        TestSupport.addExpense("1200", currency: "JPY", merchant: "Lawson", category: mine,
                               date: TestSupport.date(2026, 3, 13), in: context)

        for (order, (name, amount)) in [("", "30.04"), ("Alex", "30.03"), ("Sam", "30.03")].enumerated() {
            let share = SplitShare(name: name, amount: Decimal(string: amount)!, order: order)
            context.insert(share)
            share.expense = dinner
        }
        let alex = try #require(dinner.sortedShares.first { $0.name == "Alex" })
        alex.payment = payback
        alex.paidAt = TestSupport.date(2026, 3, 11)
        let sam = try #require(dinner.sortedShares.first { $0.name == "Sam" })
        sam.paidInCash = true
        try context.save()
        return context
    }

    @Test func aBackupComesBackExactly() throws {
        let original = try filledStore()
        let backup = try BackupService.make(from: original, now: TestSupport.date(2026, 3, 14), appVersion: "1.1.0 (4)")
        let read = try KiraBackup.read(backup.data())
        #expect(read == backup)

        // Restored over a store that already has other data, which goes.
        let other = try TestSupport.makeContext()
        TestSupport.addExpense("5", merchant: "To be replaced", date: TestSupport.date(2026, 1, 1), in: other)
        try other.save()
        try BackupService.restore(read, into: other)

        // Same content again, so a second backup of the restored store matches the first.
        let again = try BackupService.make(from: other, now: TestSupport.date(2026, 3, 14), appVersion: "1.1.0 (4)")
        #expect(again == backup)

        let expenses = try other.fetch(FetchDescriptor<Expense>())
        #expect(expenses.count == 4)
        #expect(!expenses.contains { $0.merchant == "To be replaced" })
        let dinner = try #require(expenses.first { $0.merchant == "Hawker Feast" })
        #expect(dinner.amount == Decimal(string: "90.10"))
        #expect(dinner.date == TestSupport.date(2026, 3, 10, hour: 19, minute: 42))
        #expect(dinner.card?.displayName == "Travel card")
        #expect(dinner.category?.symbol == "fork.knife.circle")
        #expect(dinner.categoryIsManual)
        #expect(dinner.sortedShares.map(\.name) == ["", "Alex", "Sam"])
        #expect(dinner.sortedShares[1].payment?.merchant == "Alex")
        #expect(dinner.sortedShares[2].paidInCash)
        let rule = try #require(try other.fetch(FetchDescriptor<MerchantRule>()).first)
        #expect(rule.forTransfers && rule.category?.name == "Food & Drink")
        #expect(try other.fetch(FetchDescriptor<Category>()).contains { $0.name == "Hobbies" })
        #expect(expenses.first { $0.currencyCode == "JPY" }?.amount == 1200)
    }

    @Test func anythingElseIsRefusedWithoutChangingTheStore() throws {
        #expect(throws: KiraBackup.ReadError.notABackup) { try KiraBackup.read(Data("Date,Time,Merchant\r\n".utf8)) }
        #expect(throws: KiraBackup.ReadError.notABackup) { try KiraBackup.read(Data(#"{"name":"x"}"#.utf8)) }

        var backup = try BackupService.make(from: filledStore())
        backup.format = KiraBackup.currentFormat + 1
        let newer = try backup.data()
        #expect(throws: KiraBackup.ReadError.newerFormat) { try KiraBackup.read(newer) }

        backup.format = KiraBackup.currentFormat
        backup.expenses[0].card = 99
        let broken = try backup.data()
        #expect(throws: KiraBackup.ReadError.broken) { try KiraBackup.read(broken) }

        // Restoring it anyway leaves what was there.
        let context = try filledStore()
        #expect(throws: KiraBackup.ReadError.broken) { try BackupService.restore(backup, into: context) }
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 4)
    }

    @Test func restoringAnEmptyBackupKeepsTheDefaultCategories() throws {
        let context = try filledStore()
        let empty = KiraBackup(createdAt: .now, appVersion: "", categories: [], cards: [], rules: [], expenses: [])
        try BackupService.restore(empty, into: context)
        #expect(try context.fetchCount(FetchDescriptor<Expense>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Category>()) == Seeder.defaultCategories.count)
    }

    @Test func theConfirmationSaysWhatIsReplaced() throws {
        let backup = try BackupService.make(from: filledStore(), now: TestSupport.date(2026, 3, 14))
        let message = SettingsView.restoreMessage(backup, replacing: 12)
        #expect(message.hasPrefix("The backup has 4 payments from "))
        #expect(message.contains("It replaces the 12 payments"))
        #expect(!SettingsView.restoreMessage(backup, replacing: 0).contains("replaces"))
        #expect(BackupService.fileName(now: TestSupport.date(2026, 3, 14), timeZone: TestSupport.calendar.timeZone)
            == "Kira Backup 2026-03-14.json")
    }
}
