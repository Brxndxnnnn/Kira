import SwiftData
import SwiftUI

struct ExpenseDetailView: View {
    let expense: Expense

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isEditing = false
    @State private var isPickingCategory = false
    @State private var isConfirmingDelete = false
    /// Past payments a just-chosen category could also apply to, waiting for an answer.
    @State private var ruleOffer: RuleOffer?
    @State private var ruleResult: String?
    @State private var ruleResultTask: Task<Void, Never>?
    /// A category was picked: offer the rule once the picker has gone, since a
    /// dialog presented while a sheet is dismissing is often dropped.
    @State private var offersRuleAfterPicker = false
    @State private var isSplitting = false
    @State private var confirmCount = 0
    @State private var deleteCount = 0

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

                if expense.isSplit {
                    SplitCard(expense: expense) { isSplitting = true }
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                } else if canSplit {
                    Button("Split Bill", systemImage: "person.2.fill") { isSplitting = true }
                        .buttonStyle(SplitButtonStyle())
                }

                if !expense.paysBack.isEmpty {
                    paysBackCard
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
        .sheet(isPresented: $isSplitting) {
            SplitBillSheet(expense: expense)
        }
        .kiraAnimation(value: expense.splitShares.count)
        .sheet(isPresented: $isEditing) {
            ExpenseEditorSheet(editing: expense)
        }
        .sheet(isPresented: $isPickingCategory, onDismiss: {
            if offersRuleAfterPicker {
                offersRuleAfterPicker = false
                offerRule()
            }
        }) {
            CategoryPickerSheet(selected: expense.category) { category in
                ExpenseEditor.setCategory(category, for: expense, in: context)
                offersRuleAfterPicker = true
            }
        }
        .confirmationDialog(ruleOffer?.title ?? "", isPresented: Binding(
            get: { ruleOffer != nil }, set: { if !$0 { ruleOffer = nil } }
        ), titleVisibility: .visible, presenting: ruleOffer) { offer in
            Button(offer.acceptTitle) {
                let count = ExpenseEditor.alwaysCategorise(like: expense, in: context)
                showResult(count == 0 ? "Future payments will be sorted the same way."
                           : "Updated \(count) past payment\(count == 1 ? "" : "s").")
            }
            Button("Only This One", role: .cancel) {}
        } message: { offer in
            Text(offer.message)
        }
        .overlay(alignment: .bottom) {
            if let ruleResult {
                Label(ruleResult, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.vertical, Theme.Spacing.m)
                    .background(.thinMaterial, in: .capsule)
                    .padding(.bottom, Theme.Spacing.l)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .kiraAnimation(value: ruleResult)
        .confirmationDialog("Delete this expense?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteCount += 1
                dismiss()
                router.recentlyDeleted = ExpenseEditor.delete(expense, in: context)
            }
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
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
    }

    private var amountUnknown: Bool { expense.needsReview && expense.amount == 0 }

    /// Only a bill you paid, with its amount known, can be split.
    private var canSplit: Bool { !expense.isReceived && expense.amount > 0 && !expense.needsReview }

    /// On money received: which split bill it paid back.
    private var paysBackCard: some View {
        KiraCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Label("Paying you back", systemImage: "link")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                ForEach(expense.paysBack) { share in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(share.expense?.displayMerchant ?? "A split bill")
                                .font(.body.weight(.medium))
                            Text("\(share.displayName)'s share · \(Money.format(share.amount))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Unlink") {
                            withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                                ExpenseEditor.markUnpaid(share, in: context)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }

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

    /// After a category is chosen by hand: offer to update past payments to the same
    /// merchant, or, for a transfer, to always put this person in that category.
    private func offerRule() {
        guard let category = expense.category else { return }
        let count = ExpenseEditor.pastMatches(for: expense, in: context).count
        let name = expense.displayMerchant
        if expense.source.isTransfer {
            ruleOffer = RuleOffer(
                title: "Always put payments to \(name) in \(category.name)?",
                message: count > 0
                    ? "Also updates \(count) past payment\(count == 1 ? "" : "s") to \(name). Choose this when you always pay them for the same thing, like a hawker stall."
                    : "Choose this when you always pay them for the same thing, like a hawker stall.",
                acceptTitle: "Always"
            )
        } else if count > 0 {
            ruleOffer = RuleOffer(
                title: "Put past \(name) payments in \(category.name) too?",
                message: "Updates \(count) past payment\(count == 1 ? "" : "s"). Ones you sorted yourself stay as they are.",
                acceptTitle: "Update \(count) Past Payment\(count == 1 ? "" : "s")"
            )
        }
    }

    private func showResult(_ text: String) {
        ruleResult = text
        // A newer message gets its own full 2.5 seconds.
        ruleResultTask?.cancel()
        ruleResultTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            ruleResult = nil
        }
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

private struct SplitButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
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
    .environment(AppRouter())
    .modelContainer(SampleData.previewContainer)
}
#endif

private struct RuleOffer {
    let title: String
    let message: String
    let acceptTitle: String
}
