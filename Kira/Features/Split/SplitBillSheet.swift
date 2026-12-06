import SwiftData
import SwiftUI

/// Splits a bill between people: evenly, or with an amount each that adds up
/// to the total. You are always the first person.
struct SplitBillSheet: View {
    let expense: Expense

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var count: Int
    @State private var isEven: Bool
    @State private var names: [String]
    @State private var amountTexts: [String]
    @State private var isConfirmingRemove = false
    @FocusState private var focusedAmount: Int?

    static let maxPeople = 20

    init(expense: Expense) {
        self.expense = expense
        let shares = expense.sortedShares
        if shares.isEmpty {
            let amounts = SplitMath.evenShares(of: expense.amount, count: 2)
            _count = State(initialValue: 2)
            _isEven = State(initialValue: true)
            _names = State(initialValue: ["", ""])
            _amountTexts = State(initialValue: amounts.map(Self.text))
        } else {
            _count = State(initialValue: shares.count)
            _isEven = State(initialValue: expense.splitIsEven)
            _names = State(initialValue: shares.map(\.name))
            _amountTexts = State(initialValue: shares.map { Self.text($0.amount) })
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
                    Stepper(value: $count, in: 2...Self.maxPeople) {
                        LabeledContent("People", value: "\(count)")
                    }
                    Toggle("Split evenly", isOn: $isEven)
                } footer: {
                    Text("Including you. Turn off Split evenly when someone ordered more.")
                }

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
                    Button("Done") { focusedAmount = nil }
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
            .onChange(of: count) { _, newCount in resize(to: newCount) }
            .onChange(of: isEven) { _, even in
                // Turning it off starts from the even amounts, ready to adjust.
                if even || amountTexts.allSatisfy({ SplitMath.amount(from: $0) == nil }) { fillEvenly() }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func shareRow(_ index: Int) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            if index == 0 {
                Text("You")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Person \(index + 1)", text: $names[index])
                    .textContentType(.name)
                    .submitLabel(.next)
            }
            if isEven {
                Text(Money.format(evenAmounts[index], currency: expense.currencyCode))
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

    private var canSave: Bool { SplitMath.isValid(total: expense.amount, amounts: amounts) }

    private func resize(to newCount: Int) {
        while names.count < newCount { names.append("") }
        while amountTexts.count < newCount { amountTexts.append("0") }
        if names.count > newCount { names.removeLast(names.count - newCount) }
        if amountTexts.count > newCount { amountTexts.removeLast(amountTexts.count - newCount) }
        if isEven { fillEvenly() }
    }

    private func fillEvenly() {
        amountTexts = SplitMath.evenShares(of: expense.amount, count: count).map(Self.text)
    }

    private func save() {
        let drafts = zip(names.prefix(count), amounts).map { name, amount in
            SplitDraft(name: name.trimmingCharacters(in: .whitespacesAndNewlines), amount: amount ?? 0)
        }
        ExpenseEditor.split(expense, into: drafts, evenly: isEven, in: context)
        dismiss()
    }

    private static func text(_ amount: Decimal) -> String {
        amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
