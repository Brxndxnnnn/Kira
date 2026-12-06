import SwiftData
import SwiftUI

struct ExpenseDetailView: View {
    let expense: Expense

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isEditing = false
    @State private var isPickingCategory = false
    @State private var isConfirmingDelete = false
    @State private var confirmCount = 0
    @State private var deleteCount = 0
    @State private var isStartingSplit = false
    @State private var isShowingSplit = false

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                header

                if expense.needsReview {
                    reviewCard
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                } else if expense.needsCategory {
                    categoryQuestionCard
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                }

                KiraCard(padding: 0) {
                    VStack(spacing: 0) {
                        if expense.isReceived {
                            DetailRow(label: "Type", symbol: "arrow.down.left") {
                                Text("Money received")
                            }
                        } else {
                            categoryRow
                        }
                        rowDivider
                        DetailRow(label: "Date", symbol: "calendar") {
                            Text(expense.date.formatted(date: .abbreviated, time: .shortened))
                        }
                        rowDivider
                        DetailRow(label: expense.isReceived ? "Received in" : "Paid with", symbol: "creditcard.fill") {
                            Text(expense.card?.displayName ?? "Cash or other")
                        }
                        rowDivider
                        DetailRow(label: "Source", symbol: expense.source.symbol) {
                            Text(expense.source.label)
                        }
                    }
                }

                // Only money spent with a known amount can be split.
                if !expense.isReceived && !amountUnknown {
                    splitCard
                }

                if !expense.note.isEmpty {
                    textCard(title: "Note", text: expense.note, monospaced: false)
                }
                if CaptureDetailsDisclosure.hasDetails(expense) {
                    KiraCard { CaptureDetailsDisclosure(expense: expense) }
                }

                Button("Delete Expense", systemImage: "trash", role: .destructive) {
                    isConfirmingDelete = true
                }
                .font(.body.weight(.medium))
                .padding(.top, Theme.Spacing.s)
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.xxl)
            .kiraAnimation(value: expense.statusRaw)
            .kiraAnimation(value: expense.needsCategory)
        }
        .background(Color.kiraBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            ExpenseEditorSheet(editing: expense)
        }
        .sheet(isPresented: $isStartingSplit) {
            SplitBillStartSheet(expense: expense) { _ in isShowingSplit = true }
        }
        .navigationDestination(isPresented: $isShowingSplit) {
            if let bill = expense.splitBill {
                SplitBillView(bill: bill)
            }
        }
        .sheet(isPresented: $isPickingCategory) {
            CategoryPickerSheet(selected: expense.category) { category in
                ExpenseEditor.setCategory(category, for: expense, in: context)
            }
        }
        .confirmationDialog("Delete this expense?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteCount += 1
                dismiss()
                ExpenseEditor.delete(expense, in: context)
            }
        } message: {
            Text("This can't be undone.")
        }
        .onAppear(perform: applyDebugLaunchOptions)
        .sensoryFeedback(.success, trigger: confirmCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    private var categoryRow: some View {
        Button { isPickingCategory = true } label: {
            DetailRow(label: "Category", symbol: "tag.fill") {
                HStack(spacing: 6) {
                    Text(expense.category.displayName)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Changes the category")
    }

    private var header: some View {
        VStack(spacing: Theme.Spacing.m) {
            ExpenseIcon(expense: expense, size: 76)
                .kiraAnimation(value: expense.category?.persistentModelID)

            Text(expense.displayMerchant)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)

            if amountUnknown {
                // Where "$0.00" would be: the one thing to do with this entry.
                Button("Add Amount", systemImage: "plus.circle.fill") { isEditing = true }
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, Theme.Spacing.xl)
                    .padding(.vertical, Theme.Spacing.m)
                    .background(.tint.opacity(0.14), in: .capsule)
                    .buttonStyle(PressableStyle())
                    .padding(.top, Theme.Spacing.xs)
            } else {
                // Tapping the amount is where people look to change it.
                Button { isEditing = true } label: {
                    Text(expense.signedFormattedAmount)
                        .font(.heroAmount(size: 48))
                        .foregroundStyle(expense.isReceived ? Color.green : Color.primary)
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .contentTransition(.numericText(value: expense.amount.doubleValue))
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Edits this entry")
            }

            if let bill = expense.splitBill, bill.isFinished, let original = bill.originalPaidAmount {
                Text("Your share of \(Money.format(original, currency: expense.currencyCode)) paid")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
    }

    private var amountUnknown: Bool { expense.needsReview && expense.amount == 0 }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label(expense.reviewIssues.first ?? "Needs a look", systemImage: "exclamationmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text(expense.reviewExplanation ?? "")
                .font(.footnote)
                .foregroundStyle(.secondary)
            // Without an amount there's nothing to confirm; the Add Amount button
            // above is the one thing to do.
            if expense.canConfirmAsIs {
                Button("Looks Right", systemImage: "checkmark") {
                    confirmCount += 1
                    withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                        ExpenseEditor.confirm(expense, in: context)
                    }
                }
                .buttonStyle(KiraProminentButtonStyle())
            }
        }
        .padding(Theme.Spacing.l)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var splitLabel: String {
        guard let bill = expense.splitBill else { return "Split Bill" }
        return bill.isFinished ? "Split Done" : "View Split"
    }

    private var splitCard: some View {
        Button {
            if expense.splitBill == nil { isStartingSplit = true } else { isShowingSplit = true }
        } label: {
            KiraCard(padding: 0) {
                DetailRow(label: splitLabel, symbol: expense.splitBill?.isFinished == true ? "checkmark.circle.fill" : "person.2.fill") {
                    HStack(spacing: 6) {
                        if let bill = expense.splitBill {
                            Text("\(bill.participants.count) \(bill.participants.count == 1 ? "person" : "people")")
                        } else {
                            Text("Scan a receipt")
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint(expense.splitBill == nil ? "Splits this payment between people" : "Shows who owes what")
    }

    /// With `-openFirst`: `-splitStart` opens the split sheet, and `-splitSample`
    /// opens a split made from a sample Singapore receipt. Debug only.
    private func applyDebugLaunchOptions() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-splitStart"), expense.splitBill == nil {
            isStartingSplit = true
        } else if arguments.contains("-splitSample") {
            if expense.splitBill == nil {
                let lines = [
                    "KOPI CORNER PTE LTD", "Laksa  6.50", "2 x Kopi  1.80  3.60", "Kaya Toast Set  4.20",
                    "Subtotal  14.30", "Service Charge 10%  1.43", "GST 9%  1.42", "Total  S$17.15",
                ]
                let bill = SplitBillEditor.makeBill(for: expense, from: ReceiptTextParser.parse(lines: lines), in: context)
                if let friend = SplitBillEditor.addParticipant(named: "Wei Ling", to: bill, in: context), let me = bill.creator {
                    let items = bill.sortedItems
                    SplitBillEditor.setAssignees([me], for: items[0], in: context)
                    SplitBillEditor.setAssignees([me, friend], for: items[1], in: context)
                }
                SplitBillEditor.addParticipant(named: "Arjun", to: bill, in: context)
            }
            isShowingSplit = true
        }
        #endif
    }

    private var categoryQuestionCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label("What was this for?", systemImage: "questionmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
            Text("Kira can't tell what a \(expense.source.label) transfer was for from the name. Pick a category so it counts in the right place.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Choose Category", systemImage: "tag.fill") { isPickingCategory = true }
                .buttonStyle(KiraProminentButtonStyle())
            Button("Leave Uncategorised") {
                withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                    ExpenseEditor.dismissCategoryQuestion(for: expense, in: context)
                }
            }
            .font(.footnote.weight(.medium))
            .frame(maxWidth: .infinity)
        }
        .padding(Theme.Spacing.l)
        .background(.tint.opacity(0.10), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 52)
    }

    private func textCard(title: String, text: String, monospaced: Bool = false) -> some View {
        KiraCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(text)
                    .font(monospaced ? .footnote.monospaced() : .body)
                    .textSelection(.enabled)
            }
        }
    }
}

private struct DetailRow<Value: View>: View {
    let label: String
    let symbol: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: Theme.Spacing.m)
            value
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ExpenseDetailView(expense: SampleData.anyExpense)
    }
    .modelContainer(SampleData.previewContainer)
}
#endif
