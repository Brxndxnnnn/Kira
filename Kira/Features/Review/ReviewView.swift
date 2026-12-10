import SwiftData
import SwiftUI

/// The queue of captures Kira could not fully read. Each is a card showing
/// what was received; one tap confirms it as it stands, or opens it to fix.
struct ReviewView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(filter: #Predicate<Expense> { $0.statusRaw == "needsReview" }, sort: \Expense.date, order: .reverse)
    private var pending: [Expense]
    @Query(filter: #Predicate<Expense> { $0.needsCategory && $0.statusRaw != "needsReview" })
    private var unsortedTransfers: [Expense]

    @State private var fixing: Expense?
    /// Transfers missing their amount are completed one after another: how many
    /// have been saved in this run, and whether the last sheet ended with a save.
    @State private var amountsDone = 0
    @State private var savedAmount = false
    @State private var confirming: Set<PersistentIdentifier> = []
    @State private var confirmCount = 0
    @State private var deleteCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: Theme.Spacing.l) {
                    if !pending.isEmpty {
                        Text(pending.count == 1 ? "1 payment to check" : "\(pending.count) payments to check")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(pending) { expense in
                        ReviewCard(
                            expense: expense,
                            isConfirming: confirming.contains(expense.persistentModelID),
                            onConfirm: { confirm(expense) },
                            onFix: { fixing = expense },
                            onDelete: { delete(expense) }
                        )
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .opacity,
                            removal: .move(edge: .trailing).combined(with: .opacity).combined(with: .scale(scale: 0.9))
                        ))
                    }
                }
                .padding(Theme.Spacing.l)
                .kiraAnimation(value: pending.map(\.persistentModelID))
            }
            .overlay {
                if pending.isEmpty {
                    // Transfers waiting for a category open next from Home, so don't
                    // claim everything is done.
                    let transfers = unsortedTransfers.count
                    EmptyStateView(
                        symbol: "checkmark.seal.fill",
                        title: transfers == 0 ? "All caught up" : "Payments done",
                        message: transfers == 0
                            ? "Nothing needs your attention. Payments Kira can't read fully will wait for you here."
                            : transfers == 1 ? "Next, 1 transfer to sort." : "Next, \(transfers) transfers to sort.",
                        actionTitle: transfers == 0 ? "Done" : "Continue",
                        action: {
                            router?.sortsTransfersAfterReview = transfers > 0
                            dismiss()
                        }
                    )
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .kiraAnimation(value: pending.isEmpty)
            .background(Color.kiraBackground)
            .navigationTitle("Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $fixing, onDismiss: openNextAmount) { expense in
                // Saving in the editor confirms the expense, which removes it from this list.
                if expense.isAwaitingAmount {
                    let remaining = awaitingAmount.count
                    ExpenseEditorSheet(
                        editing: expense,
                        position: remaining + amountsDone > 1 ? "\(amountsDone + 1) of \(remaining + amountsDone)" : nil,
                        hasNext: remaining > 1,
                        onSaved: { savedAmount = true }
                    )
                } else {
                    ExpenseEditorSheet(editing: expense)
                }
            }
        }
        .sensoryFeedback(.success, trigger: confirmCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
        // Review is a sheet over the tabs, so it shows its own Undo bar.
        .undoDeleteBar()
    }

    private var awaitingAmount: [Expense] { pending.filter(\.isAwaitingAmount) }

    /// After an amount is saved, the next transfer missing one opens straight away.
    /// Cancelling ends the run.
    private func openNextAmount() {
        guard savedAmount else { amountsDone = 0; return }
        savedAmount = false
        amountsDone += 1
        if let next = awaitingAmount.first {
            fixing = next
        } else {
            amountsDone = 0
        }
    }

    private func confirm(_ expense: Expense) {
        let id = expense.persistentModelID
        guard !confirming.contains(id) else { return }
        confirmCount += 1
        guard !reduceMotion else {
            ExpenseEditor.confirm(expense, in: context)
            return
        }
        // Show the tick on the card for a beat, then let the card leave.
        withAnimation(Theme.Motion.snappy) { _ = confirming.insert(id) }
        Task {
            try? await Task.sleep(for: .milliseconds(520))
            withAnimation(Theme.Motion.spring) {
                ExpenseEditor.confirm(expense, in: context)
            }
            confirming.remove(id)
        }
    }

    private func delete(_ expense: Expense) {
        deleteCount += 1
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            let deleted = ExpenseEditor.delete(expense, in: context)
            router?.recentlyDeleted = deleted
        }
    }
}

private struct ReviewCard: View {
    let expense: Expense
    let isConfirming: Bool
    let onConfirm: () -> Void
    let onFix: () -> Void
    let onDelete: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var deleteButtonSize: CGFloat = 46

    var body: some View {
        KiraCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                HStack(alignment: .top, spacing: Theme.Spacing.m) {
                    ExpenseIcon(expense: expense, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(expense.displayMerchant)
                            .font(.headline)
                            .foregroundStyle(expense.merchant.isEmpty ? .secondary : .primary)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        // No room beside the name at the largest text sizes.
                        if typeSize.isAccessibilitySize { amountText }
                    }
                    Spacer(minLength: Theme.Spacing.s)
                    if !typeSize.isAccessibilitySize { amountText.lineLimit(1).fixedSize() }
                }
                .accessibilityElement(children: .combine)

                HStack(spacing: Theme.Spacing.s) {
                    ForEach(expense.reviewIssues, id: \.self) { issue in
                        Label(issue, systemImage: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.orange.opacity(0.13), in: .capsule)
                    }
                }

                if let explanation = expense.reviewExplanation {
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if CaptureDetailsDisclosure.hasDetails(expense) {
                    CaptureDetailsDisclosure(expense: expense)
                }

                HStack(spacing: Theme.Spacing.m) {
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: deleteButtonSize, height: deleteButtonSize)
                            .background(.red.opacity(0.12), in: .circle)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Delete")

                    if expense.canConfirmAsIs {
                        Button("Fix", action: onFix)
                            .buttonStyle(ReviewSecondaryStyle())
                        Button("Confirm", systemImage: "checkmark", action: onConfirm)
                            .buttonStyle(KiraProminentButtonStyle())
                    } else {
                        // Without an amount there is nothing to confirm; fixing is the one action.
                        Button("Add Amount", systemImage: "pencil", action: onFix)
                            .buttonStyle(KiraProminentButtonStyle())
                    }
                }
            }
        }
        .overlay {
            if isConfirming {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(.green.opacity(0.16))
                    .overlay {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 64))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .green)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .scaleEffect(isConfirming ? 0.97 : 1)
        .contextMenu {
            Button("Fix…", systemImage: "pencil", action: onFix)
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }

    private var amountText: some View {
        Text(expense.amount > 0 ? expense.formattedAmount : "—")
            .font(.amount(.title3, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(expense.amount > 0 ? .primary : .secondary)
    }

    private var subtitle: String {
        var parts = [expense.date.formatted(.dateTime.day().month(.abbreviated).hour().minute())]
        if let card = expense.card { parts.append(card.displayName) }
        return parts.joined(separator: " · ")
    }
}

private struct ReviewSecondaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.tint)
            .padding(.vertical, 14)
            .padding(.horizontal, Theme.Spacing.xl)
            .background(.tint.opacity(0.14), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
    }
}

#if DEBUG
#Preview("Pending") {
    ReviewView().modelContainer(SampleData.previewContainer)
}

#Preview("Empty") {
    ReviewView().modelContainer(SampleData.emptyContainer)
}
#endif
