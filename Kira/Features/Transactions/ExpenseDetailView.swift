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

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                header

                if expense.needsReview {
                    reviewCard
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

                if !expense.note.isEmpty {
                    textCard(title: "Note", text: expense.note, monospaced: false)
                }
                if let raw = expense.rawMerchant, !raw.isEmpty, raw != expense.merchant {
                    textCard(title: "Merchant as reported", text: raw, monospaced: true)
                }
                if let raw = expense.rawInput, !raw.isEmpty {
                    textCard(title: "Raw input", text: raw, monospaced: true)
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
            Group {
                if expense.isReceived {
                    CategoryIcon(symbol: "arrow.down.left", color: .green, size: 76)
                } else {
                    CategoryIcon(category: expense.category, size: 76)
                }
            }
            .kiraAnimation(value: expense.category?.persistentModelID)

            Text(expense.displayMerchant)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)

            Text(expense.signedFormattedAmount)
                .font(.heroAmount(size: 48))
                .foregroundStyle(expense.isReceived ? Color.green : Color.primary)
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .contentTransition(.numericText(value: expense.amount.doubleValue))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
        .accessibilityElement(children: .combine)
    }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label("Needs review", systemImage: "exclamationmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text("Kira couldn't read every detail of this payment. Check it, edit anything that's wrong, then confirm.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Looks Right", systemImage: "checkmark") {
                confirmCount += 1
                withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                    ExpenseEditor.confirm(expense, in: context)
                }
            }
            .buttonStyle(KiraProminentButtonStyle())
        }
        .padding(Theme.Spacing.l)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 52)
    }

    private func textCard(title: String, text: String, monospaced: Bool) -> some View {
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
