import SwiftData
import SwiftUI

/// Splits a bill between people: evenly, with an amount each that adds up
/// to the total, or from a scanned receipt by tapping who had each item.
/// You are always the first person.
struct SplitBillSheet: View {
    let expense: Expense

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var count: Int
    @State private var isEven: Bool
    @State private var names: [String]
    @State private var amountTexts: [String]
    @State private var isConfirmingRemove = false
    /// A scanned receipt being split by item. Not saved: only the amounts are.
    @State private var receipt: ReceiptSplit?
    @State private var isScanning = false
    @FocusState private var focusedAmount: Int?
    @FocusState private var focusedName: Int?

    static let maxPeople = 20

    init(expense: Expense) {
        self.expense = expense
        let shares = expense.sortedShares
        if shares.isEmpty {
            let amounts = SplitMath.evenShares(of: expense.amount, count: 2)
            _count = State(initialValue: 2)
            _isEven = State(initialValue: true)
            _names = State(initialValue: ["", ""])
            _amountTexts = State(initialValue: amounts.map { Self.text($0, currency: expense.currencyCode) })
        } else {
            _count = State(initialValue: shares.count)
            _isEven = State(initialValue: expense.splitIsEven)
            _names = State(initialValue: shares.map(\.name))
            _amountTexts = State(initialValue: shares.map { Self.text($0.amount, currency: expense.currencyCode) })
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 4) {
                        Text(expense.formattedAmount)
                            .font(.heroAmount(size: 40))
                            .monospacedDigit()
                        Text(expense.displayMerchant)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .accessibilityElement(children: .combine)
                }

                Section {
                    Stepper(value: Binding(get: { count }, set: setCount), in: 2...Self.maxPeople) {
                        LabeledContent("People", value: "\(count)")
                    }
                    if receipt == nil {
                        Toggle("Split evenly", isOn: $isEven)
                    }
                } footer: {
                    Text(receipt == nil
                         ? "Including you. Turn off Split evenly when someone ordered more."
                         : "Including you. Name everyone below, then tap who had each item.")
                }

                receiptSection

                Section {
                    ForEach(0..<count, id: \.self) { index in
                        shareRow(index)
                    }
                } header: {
                    Text("Who pays what")
                } footer: {
                    if !isEven { totalCheck }
                }

                if expense.isSplit {
                    Section {
                        Button("Remove Split", role: .destructive) { isConfirmingRemove = true }
                    }
                }
            }
            .navigationTitle("Split Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedAmount = nil
                        focusedName = nil
                    }
                }
            }
            .confirmationDialog("Remove this split?", isPresented: $isConfirmingRemove, titleVisibility: .visible) {
                Button("Remove Split", role: .destructive) {
                    ExpenseEditor.removeSplit(from: expense, in: context)
                    dismiss()
                }
            } message: {
                Text("Who has paid you back is forgotten. Money received stays in your list.")
            }
            .onChange(of: receipt) { applyReceipt() }
            .sheet(isPresented: $isScanning) {
                ReceiptScanSheet(currencyCode: expense.currencyCode, paidAmount: expense.amount) { raw in receipt = ReceiptSplit(raw) }
            }
            .onChange(of: isEven) { _, even in
                // Turning it off starts from the even amounts, ready to adjust.
                if even || amountTexts.allSatisfy({ SplitMath.amount(from: $0) == nil }) { fillEvenly() }
            }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: - Receipt

    @ViewBuilder
    private var receiptSection: some View {
        if let receipt {
            Section {
                ForEach(receipt.items) { item in receiptRow(item) }
                Button("Remove Receipt", systemImage: "xmark.circle", role: .destructive) { self.receipt = nil }
            } header: {
                Text("Receipt · \(receipt.items.count) \(receipt.items.count == 1 ? "item" : "items")")
            } footer: {
                receiptFooter(receipt)
            }
        } else {
            Section {
                Button("Scan Receipt", systemImage: "camera.viewfinder") { isScanning = true }
            } footer: {
                Text("Kira reads the items, you tap who had each one, and the amounts fill in, tax and service charge included.")
            }
        }
    }

    private func receiptRow(_ item: ReceiptSplit.Item) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: item.qty > 1 ? "\(item.qty) × \(item.name)" : item.name)
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: Theme.Spacing.s)
                Text(Money.format(item.total, currency: expense.currencyCode))
                    .font(.subheadline)
                    .monospacedDigit()
            }
            if item.qty > 1 {
                // The basis of the split: what one of them cost.
                Text(unitPriceText(item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            FlowLayout(spacing: 6) {
                ForEach(0..<count, id: \.self) { person in
                    let isOn = item.people.contains(person)
                    Button(personName(person)) { receipt?.toggle(person, on: item.id) }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Color.accentColor : Color.kiraFill, in: .capsule)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                }
                Button("Everyone") { receipt?.giveToEveryone(item.id, count: count) }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4)))
            }
            .buttonStyle(.plain)
            if item.canSetUnits {
                unitCounts(item)
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(item.people.isEmpty ? Color.orange.opacity(0.10) : nil)
    }

    /// "2 × $1.00", or "3 for $10.00" when one of them isn't a whole number of cents.
    private func unitPriceText(_ item: ReceiptSplit.Item) -> String {
        let unit = item.total / Decimal(item.qty)
        let rounded = unit.rounded(scale: Money.minorUnitDigits(for: expense.currencyCode))
        return rounded == unit
            ? "\(item.qty) × \(Money.format(unit, currency: expense.currencyCode))"
            : "\(item.qty) for \(Money.format(item.total, currency: expense.currencyCode))"
    }

    /// Shown only where it can change the answer: an item with a quantity shared
    /// by several people. The money is split evenly unless someone sets who had
    /// how many.
    @ViewBuilder
    private func unitCounts(_ item: ReceiptSplit.Item) -> some View {
        if let counts = item.unitCounts {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                ForEach(item.people.sorted(), id: \.self) { person in
                    let units = counts[person] ?? 0
                    Stepper(value: Binding(
                        get: { units },
                        set: { receipt?.setUnits($0, for: person, on: item.id) }
                    ), in: 0...(units + item.unclaimedUnits)) {
                        Text("\(personName(person)) had \(units)")
                            .font(.caption)
                            .monospacedDigit()
                    }
                    .frame(minHeight: 44)
                    .accessibilityLabel("\(personName(person)) had \(units) of \(item.qty)")
                }
                if item.unclaimedUnits > 0 {
                    Label("\(item.unclaimedUnits) of \(item.qty) not claimed, so they go to you.", systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Button("Split Evenly Instead") { receipt?.countUnits(false, on: item.id) }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        } else {
            Button("Split evenly · Set Who Had How Many", systemImage: "plusminus") {
                receipt?.countUnits(true, on: item.id)
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.borderless)
            .accessibilityHint("For when people had different numbers of this item")
        }
    }

    /// A section footer shows a single view, so the status and the note about
    /// the receipt's total are stacked in one.
    private func receiptFooter(_ receipt: ReceiptSplit) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            receiptStatus(receipt)
            receiptTotalNote(receipt)
        }
    }

    @ViewBuilder
    private func receiptStatus(_ receipt: ReceiptSplit) -> some View {
        let unassigned = receipt.amounts(forPeople: count, total: expense.amount, currencyCode: expense.currencyCode).unassigned
        if receipt.unassignedItemCount > 0 {
            Label("\(receipt.unassignedItemCount) not given to anyone yet. Save stays off until every item has someone.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        } else if unassigned != 0 {
            Label("The items don't add up to \(expense.formattedAmount). Check the receipt, or remove it and type the amounts.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        } else if receipt.subtotal == nil {
            Text("No subtotal on the receipt, so anything beyond the items (tax, service) is shared in proportion.")
        } else {
            Text("Tax and service charge are shared in proportion to what each person had.")
        }
    }

    @ViewBuilder
    private func receiptTotalNote(_ receipt: ReceiptSplit) -> some View {
        if let printed = receipt.printedTotal, receipt.currency == nil || receipt.currency == expense.currencyCode,
           abs(printed - expense.amount) > Money.minorUnit(for: expense.currencyCode) * 2 {
            // The split shares out what was paid, never the receipt's figure.
            Label("The receipt says \(Money.format(printed, currency: expense.currencyCode)), but you paid \(expense.formattedAmount). This split shares out the \(expense.formattedAmount) you paid.", systemImage: "info.circle")
        }
    }

    private func personName(_ index: Int) -> String {
        if index == 0 { return "You" }
        let name = names[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Person \(index + 1)" : name
    }

    /// Fills each person's amount from the receipt items they had.
    private func applyReceipt() {
        guard let receipt else { return }
        isEven = false
        amountTexts = receipt.amounts(forPeople: count, total: expense.amount, currencyCode: expense.currencyCode)
            .amounts.map { Self.text($0, currency: expense.currencyCode) }
    }

    private func shareRow(_ index: Int) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            if index == 0 {
                Text("You")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Person \(index + 1)", text: $names[index])
                    .focused($focusedName, equals: index)
                    .textContentType(.name)
                    .submitLabel(.next)
            }
            if isEven || receipt != nil {
                // From the receipt, amounts follow the items; remove the receipt to type them.
                Text(Money.format(isEven ? evenAmounts[index] : (SplitMath.amount(from: amountTexts[index]) ?? 0), currency: expense.currencyCode))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                TextField("0.00", text: $amountTexts[index])
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(maxWidth: 110)
                    .focused($focusedAmount, equals: index)
                    .foregroundStyle(SplitMath.amount(from: amountTexts[index]) == nil ? .red : .primary)
                    .accessibilityLabel("Amount for \(index == 0 ? "you" : names[index].isEmpty ? "person \(index + 1)" : names[index])")
            }
        }
    }

    @ViewBuilder
    private var totalCheck: some View {
        let amounts = amountTexts.prefix(count).map(SplitMath.amount(from:))
        let left = SplitMath.remaining(of: expense.amount, after: amounts.compactMap { $0 })
        if amounts.contains(nil) {
            Label("Enter an amount for everyone.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        } else if left == 0 {
            Label("Adds up to \(expense.formattedAmount).", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if left > 0 {
            Label("\(Money.format(left, currency: expense.currencyCode)) still to share out.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        } else {
            Label("\(Money.format(-left, currency: expense.currencyCode)) more than the bill.", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var evenAmounts: [Decimal] { SplitMath.evenShares(of: expense.amount, count: count) }

    private var amounts: [Decimal?] {
        isEven ? evenAmounts.map(Optional.some) : amountTexts.prefix(count).map(SplitMath.amount(from:))
    }

    private var canSave: Bool {
        // From a receipt, every item needs someone, even a free one.
        if let receipt, receipt.unassignedItemCount > 0 { return false }
        return SplitMath.isValid(total: expense.amount, amounts: amounts)
    }

    /// Changes the number of people and the names, amounts and receipt with it,
    /// in one go: every list the rows read from has to be as long as `count`
    /// before the next render, or a new row reads past the end of `names`.
    private func setCount(_ newCount: Int) {
        count = newCount
        resize(to: newCount)
        receipt?.keepPeople(below: newCount)
        applyReceipt()
    }

    private func resize(to newCount: Int) {
        while names.count < newCount { names.append("") }
        while amountTexts.count < newCount { amountTexts.append("0") }
        if names.count > newCount { names.removeLast(names.count - newCount) }
        if amountTexts.count > newCount { amountTexts.removeLast(amountTexts.count - newCount) }
        if isEven { fillEvenly() }
    }

    private func fillEvenly() {
        amountTexts = SplitMath.evenShares(of: expense.amount, count: count).map { Self.text($0, currency: expense.currencyCode) }
    }

    private func save() {
        let drafts = zip(names.prefix(count), amounts).map { name, amount in
            SplitDraft(name: name.trimmingCharacters(in: .whitespacesAndNewlines), amount: amount ?? 0)
        }
        ExpenseEditor.split(expense, into: drafts, evenly: isEven, in: context)
        dismiss()
    }

    /// At least 2 decimals, and as many as the currency uses (KWD and BHD have
    /// 3), so a receipt split like 3.333 / 3.333 / 3.334 still adds up.
    static func text(_ amount: Decimal, currency: String) -> String {
        let digits = max(2, Money.minorUnitDigits(for: currency))
        return amount.formatted(.number.precision(.fractionLength(2...digits)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
