import Foundation
import SwiftData

/// Every change to a split bill goes through here, so the bill is re-checked
/// after each edit and views stay free of logic.
enum SplitBillEditor {
    // MARK: - Creating

    /// Saves a new bill for `expense`. With an extraction its figures are used;
    /// without one (manual entry) the bill starts empty, with the payment's
    /// amount as its total. Either way the payer is added as the first person.
    @discardableResult
    static func makeBill(
        for expense: Expense,
        from extraction: RawExtraction? = nil,
        itemCountBeforeSanitising: Int? = nil,
        creatorName: String = "You",
        in context: ModelContext
    ) -> SplitBill {
        // The payment's currency is what the bank actually charged. A receipt only
        // overrides it with a printed code; a symbol alone ("£", "€") is too often a misread "$".
        let currency = extraction.flatMap { $0.currencyIsExplicit ? $0.currency : nil } ?? expense.currencyCode
        let digits = Money.minorUnitDigits(for: currency)
        let bill = SplitBill(
            merchant: extraction?.merchant ?? expense.merchant,
            receiptDate: extraction?.date ?? expense.date,
            currencyCode: currency,
            subtotal: extraction?.subtotal?.rounded(scale: digits),
            total: (extraction == nil ? expense.amount : extraction?.total)?.rounded(scale: digits)
        )
        context.insert(bill)
        bill.expense = expense

        let creator = SplitBillParticipant(name: creatorName, isCreator: true, sortOrder: 0)
        context.insert(creator)
        creator.bill = bill

        for (index, item) in (extraction?.items ?? []).enumerated() {
            let model = SplitBillItem(
                name: item.name, qty: max(item.qty, 1),
                unitPrice: item.unitPrice?.rounded(scale: digits),
                total: item.total.rounded(scale: digits), sortOrder: index
            )
            context.insert(model)
            model.bill = bill
        }
        for (index, charge) in (extraction?.charges ?? []).enumerated() {
            let model = SplitBillCharge(label: charge.label, rate: charge.rate, amount: charge.amount.rounded(scale: digits), sortOrder: index)
            context.insert(model)
            model.bill = bill
        }
        revalidate(bill, itemCountBeforeSanitising: itemCountBeforeSanitising)
        save(context)
        return bill
    }

    // MARK: - Checking

    /// The bill's figures in the shape the validator reads.
    static func figures(of bill: SplitBill) -> RawExtraction {
        RawExtraction(
            merchant: bill.merchant, date: bill.receiptDate, currency: bill.currencyCode,
            items: bill.sortedItems.map { .init(name: $0.name, qty: $0.qty, unitPrice: $0.unitPrice, total: $0.total) },
            subtotal: bill.subtotal,
            charges: bill.sortedCharges.map { .init(label: $0.label, rate: $0.rate, amount: $0.amount) },
            total: bill.total
        )
    }

    static func warnings(for bill: SplitBill, itemCountBeforeSanitising: Int? = nil) -> [ReceiptWarning] {
        let paid: Decimal? = if let expense = bill.expense, expense.currencyCode == bill.currencyCode, expense.amount > 0 {
            bill.originalPaidAmount ?? expense.amount
        } else {
            nil
        }
        return ReceiptValidator.validate(
            figures(of: bill), currency: bill.currencyCode,
            itemCountBeforeSanitising: itemCountBeforeSanitising, paidAmount: paid,
            paidCurrency: bill.expense?.currencyCode
        )
    }

    /// Re-checks the figures. Any finding puts the bill back to needs-review:
    /// a wrong number someone trusts is worse than asking again.
    static func revalidate(_ bill: SplitBill, itemCountBeforeSanitising: Int? = nil) {
        let found = warnings(for: bill, itemCountBeforeSanitising: itemCountBeforeSanitising)
        bill.warningCodes = found.map(\.code.rawValue)
        bill.status = found.isEmpty ? .ready : .needsReview
    }

    static func hasBlockingErrors(_ bill: SplitBill) -> Bool {
        bill.warningCodes.compactMap(ReceiptWarning.Code.init(rawValue:)).contains(where: \.isError)
    }

    /// The user has looked at the warnings and accepts the figures. Refused
    /// while an error (such as a negative price) is still there.
    @discardableResult
    static func confirm(_ bill: SplitBill, in context: ModelContext) -> Bool {
        revalidate(bill)
        guard !hasBlockingErrors(bill) else { return false }
        bill.status = .ready
        save(context)
        return true
    }

    // MARK: - Figures

    static func update(
        _ bill: SplitBill, merchant: String, currency: String? = nil, subtotal: Decimal?, total: Decimal?,
        charges: [RawExtraction.Charge], in context: ModelContext
    ) {
        // Changing the currency relabels the amounts; it doesn't convert them.
        if let currency, !currency.isEmpty { bill.currencyCode = currency }
        let digits = Money.minorUnitDigits(for: bill.currencyCode)
        bill.merchant = RawExtraction.clean(merchant)
        bill.subtotal = subtotal?.rounded(scale: digits)
        bill.total = total?.rounded(scale: digits)
        bill.charges.forEach(context.delete)
        bill.charges = []
        for (index, charge) in charges.enumerated() {
            let model = SplitBillCharge(
                label: RawExtraction.clean(charge.label), rate: charge.rate,
                amount: charge.amount.rounded(scale: digits), sortOrder: index
            )
            context.insert(model)
            model.bill = bill
        }
        revalidate(bill)
        save(context)
    }

    @discardableResult
    static func addItem(to bill: SplitBill, name: String, qty: Int, unitPrice: Decimal?, total: Decimal, in context: ModelContext) -> SplitBillItem {
        let digits = Money.minorUnitDigits(for: bill.currencyCode)
        let item = SplitBillItem(
            name: RawExtraction.clean(name), qty: max(qty, 1), unitPrice: unitPrice?.rounded(scale: digits),
            total: total.rounded(scale: digits), sortOrder: (bill.items.map(\.sortOrder).max() ?? -1) + 1
        )
        context.insert(item)
        item.bill = bill
        revalidate(bill)
        save(context)
        return item
    }

    static func updateItem(_ item: SplitBillItem, name: String, qty: Int, unitPrice: Decimal?, total: Decimal, in context: ModelContext) {
        guard let bill = item.bill else { return }
        let digits = Money.minorUnitDigits(for: bill.currencyCode)
        item.name = RawExtraction.clean(name)
        item.qty = max(qty, 1)
        item.unitPrice = unitPrice?.rounded(scale: digits)
        item.total = total.rounded(scale: digits)
        revalidate(bill)
        save(context)
    }

    static func deleteItem(_ item: SplitBillItem, in context: ModelContext) {
        let bill = item.bill
        bill?.items.removeAll { $0 == item }
        context.delete(item)
        if let bill { revalidate(bill) }
        save(context)
    }

    // MARK: - People and assignments

    @discardableResult
    static func addParticipant(named name: String, to bill: SplitBill, in context: ModelContext) -> SplitBillParticipant? {
        let cleaned = RawExtraction.clean(name)
        guard !cleaned.isEmpty else { return nil }
        let person = SplitBillParticipant(name: cleaned, sortOrder: (bill.participants.map(\.sortOrder).max() ?? 0) + 1)
        context.insert(person)
        person.bill = bill
        save(context)
        return person
    }

    /// The payer can't be removed: they take any rounding remainder.
    static func removeParticipant(_ person: SplitBillParticipant, in context: ModelContext) {
        guard !person.isCreator else { return }
        for item in person.items { item.assignees.removeAll { $0 == person } }
        person.bill?.participants.removeAll { $0 == person }
        context.delete(person)
        save(context)
    }

    /// The one assignment operation; every split mode is built from it.
    static func setAssignees(_ people: [SplitBillParticipant], for item: SplitBillItem, in context: ModelContext) {
        var seen = Set<PersistentIdentifier>()
        item.assignees = people.filter { seen.insert($0.persistentModelID).inserted }
        save(context)
    }

    static func toggle(_ person: SplitBillParticipant, on item: SplitBillItem, in context: ModelContext) {
        if item.assignees.contains(person) {
            setAssignees(item.assignees.filter { $0 != person }, for: item, in: context)
        } else {
            setAssignees(item.assignees + [person], for: item, in: context)
        }
    }

    /// Shortcut: everyone shares everything.
    static func splitEvenly(_ bill: SplitBill, in context: ModelContext) {
        let everyone = bill.sortedParticipants
        for item in bill.items { setAssignees(everyone, for: item, in: context) }
    }

    /// Shortcut: one person takes every item.
    static func assignEverything(to person: SplitBillParticipant, in bill: SplitBill, context: ModelContext) {
        for item in bill.items { setAssignees([person], for: item, in: context) }
    }

    /// Fixes a wrongly read currency. Relabels the amounts; doesn't convert them.
    static func setCurrency(_ code: String, for bill: SplitBill, in context: ModelContext) {
        guard !code.isEmpty else { return }
        bill.currencyCode = code
        revalidate(bill)
        save(context)
    }

    static func clearAssignments(_ bill: SplitBill, in context: ModelContext) {
        for item in bill.items { setAssignees([], for: item, in: context) }
    }

    // MARK: - Shares

    static func allocation(for bill: SplitBill) -> SplitAllocator.Allocation<PersistentIdentifier>? {
        guard let creator = bill.creator else { return nil }
        let total = bill.total ?? bill.subtotal ?? bill.items.reduce(0) { $0 + $1.total }
        return SplitAllocator.allocate(
            items: bill.items.map { .init(total: $0.total, assignees: $0.assignees.map(\.persistentModelID)) },
            participants: bill.participants.map(\.persistentModelID),
            creator: creator.persistentModelID,
            subtotal: bill.subtotal,
            total: total,
            minorUnitDigits: Money.minorUnitDigits(for: bill.currencyCode)
        )
    }

    // MARK: - Finishing

    /// Why the split can't be finished yet, or nil when it can.
    static func finishProblem(_ bill: SplitBill) -> String? {
        guard let expense = bill.expense, let allocation = allocation(for: bill) else {
            return "This split isn't attached to a payment."
        }
        if bill.items.isEmpty { return "Add the items first." }
        let unassignedItems = bill.items.filter(\.assignees.isEmpty).count
        if unassignedItems > 0 {
            return unassignedItems == 1
                ? "1 item hasn't been given to anyone. Tap who had it."
                : "\(unassignedItems) items haven't been given to anyone. Tap who had each one."
        }
        if allocation.unassigned != 0 {
            return "\(Money.format(allocation.unassigned, currency: bill.currencyCode)) of the bill isn't on any item. Add the missing item or fix the totals."
        }
        if hasBlockingErrors(bill) { return "Fix the problems above first." }
        if expense.currencyCode != bill.currencyCode {
            return "The bill is in \(bill.currencyCode) but you paid in \(expense.currencyCode). Change the currency to finish."
        }
        return nil
    }

    /// Confirms the figures and changes the payment's amount to the payer's share,
    /// so spending totals count only what the payer actually owes. Reversible.
    @discardableResult
    static func finish(_ bill: SplitBill, in context: ModelContext) -> Bool {
        guard finishProblem(bill) == nil, let expense = bill.expense, let creator = bill.creator,
              let share = allocation(for: bill)?.shares[creator.persistentModelID]
        else { return false }
        if bill.originalPaidAmount == nil { bill.originalPaidAmount = expense.amount }
        bill.status = .ready
        bill.finishedAt = .now
        expense.amount = share
        save(context)
        SpendingSnapshotWriter.refresh(from: context)
        return true
    }

    /// Puts the payment back to the full amount and makes the split editable again.
    static func reopen(_ bill: SplitBill, in context: ModelContext) {
        restorePayment(of: bill)
        bill.finishedAt = nil
        revalidate(bill)
        save(context)
        SpendingSnapshotWriter.refresh(from: context)
    }

    private static func restorePayment(of bill: SplitBill) {
        if bill.isFinished, let original = bill.originalPaidAmount, let expense = bill.expense {
            expense.amount = original
        }
    }

    // MARK: - Deleting

    static func delete(_ bill: SplitBill, in context: ModelContext) {
        restorePayment(of: bill)
        bill.expense?.splitBill = nil
        context.delete(bill)
        save(context)
        SpendingSnapshotWriter.refresh(from: context)
    }

    private static func save(_ context: ModelContext) {
        try? context.save()
    }
}
