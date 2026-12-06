import SwiftData
import SwiftUI

/// On a split bill: who owes what, and who has paid you back.
struct SplitCard: View {
    let expense: Expense
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var linking: SplitShare?
    @State private var paidCount = 0

    var body: some View {
        KiraCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Split \(expense.splitShares.count) ways", systemImage: "person.2.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    Spacer()
                    Button("Edit", action: onEdit)
                        .font(.subheadline.weight(.medium))
                }

                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())

                if expense.splitNeedsUpdating {
                    Label("The bill is now \(expense.formattedAmount), but the shares add up to \(Money.format(expense.splitShares.reduce(Decimal.zero) { $0 + $1.amount }, currency: expense.currencyCode)). Tap Edit to fix them.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                VStack(spacing: 0) {
                    ForEach(expense.sortedShares) { share in
                        row(share)
                        if share.persistentModelID != expense.sortedShares.last?.persistentModelID {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
            }
        }
        .sheet(item: $linking) { share in
            LinkPaymentSheet(share: share)
        }
        .sensoryFeedback(.success, trigger: paidCount)
    }

    private var summary: String {
        let friends = expense.friendShares
        let paid = friends.filter(\.isPaid).count
        if paid == friends.count { return "Everyone has paid you back." }
        return "\(Money.format(expense.owedToYou, currency: expense.currencyCode)) owed to you · \(paid) of \(friends.count) paid back"
    }

    private func row(_ share: SplitShare) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            avatar(share)
            VStack(alignment: .leading, spacing: 2) {
                Text(share.displayName)
                    .font(.body.weight(.medium))
                Text(status(share))
                    .font(.footnote)
                    .foregroundStyle(share.isMine ? Color.secondary : share.isPaid ? Color.green : Color.orange)
            }
            Spacer(minLength: Theme.Spacing.s)
            Text(Money.format(share.amount, currency: expense.currencyCode))
                .font(.amount(.body))
                .monospacedDigit()
                .foregroundStyle(share.isPaid && !share.isMine ? .secondary : .primary)
                .strikethrough(share.isPaid && !share.isMine, color: .secondary)
            if !share.isMine { menu(share) }
        }
        .padding(.vertical, Theme.Spacing.s)
        .accessibilityElement(children: .combine)
    }

    private func avatar(_ share: SplitShare) -> some View {
        let letters = share.isMine ? "You" : (Monogram.letters(for: share.displayName, isPerson: true) ?? "?")
        let color = share.isMine ? Color.accentColor : Color(hex: Monogram.colorHex(for: share.displayName))
        return Circle()
            .fill(color.opacity(0.18))
            .frame(width: 32, height: 32)
            .overlay {
                if share.isPaid && !share.isMine {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.green)
                } else {
                    Text(letters)
                        .font(.system(size: letters.count > 2 ? 10 : 13, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                }
            }
            .accessibilityHidden(true)
    }

    private func status(_ share: SplitShare) -> String {
        if share.isMine { return "Your share" }
        if share.paidInCash { return "Paid in cash" }
        if let payment = share.payment {
            return "Paid · \(payment.source.label), \(payment.date.formatted(.dateTime.day().month(.abbreviated)))"
        }
        return "Not paid yet"
    }

    private func menu(_ share: SplitShare) -> some View {
        Menu {
            if share.isPaid {
                Button("Mark as Not Paid", systemImage: "arrow.uturn.backward") {
                    withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                        ExpenseEditor.markUnpaid(share, in: context)
                    }
                }
            } else {
                Button("Link Money Received…", systemImage: "link") { linking = share }
                Button("Paid in Cash", systemImage: "banknote") {
                    paidCount += 1
                    withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                        ExpenseEditor.markPaidInCash(share, in: context)
                    }
                }
            }
        } label: {
            Image(systemName: share.isPaid ? "ellipsis.circle" : "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(share.isPaid ? Color.secondary : Color.accentColor)
                .frame(width: 32, height: 32)
                .contentShape(.rect)
        }
        .accessibilityLabel(share.isPaid ? "Options for \(share.displayName)" : "Mark \(share.displayName) as paid")
    }
}

/// Picks the money-received entry that paid back one person's share.
struct LinkPaymentSheet: View {
    let share: SplitShare

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Expense> { $0.kindRaw == "received" }, sort: \Expense.date, order: .reverse)
    private var received: [Expense]

    var body: some View {
        let candidates = ExpenseEditor.paymentCandidates(for: share, among: received)
        let matching = candidates.filter { $0.amount == share.amount }
        let others = candidates.filter { $0.amount != share.amount }

        NavigationStack {
            Group {
                if candidates.isEmpty {
                    EmptyStateView(
                        symbol: "arrow.down.left.circle",
                        title: "No money received yet",
                        message: "When a friend pays you back by PayNow or PayLah!, it appears here to link. Or mark them as paid in cash.",
                        actionTitle: "Paid in Cash",
                        action: {
                            ExpenseEditor.markPaidInCash(share, in: context)
                            dismiss()
                        }
                    )
                } else {
                    List {
                        if !matching.isEmpty {
                            Section("Matches \(Money.format(share.amount))") { rows(matching) }
                        }
                        if !others.isEmpty {
                            Section(matching.isEmpty ? "Money received" : "Other money received") { rows(others) }
                        }
                    }
                }
            }
            .navigationTitle("\(share.displayName)'s payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func rows(_ payments: [Expense]) -> some View {
        ForEach(payments) { payment in
            Button {
                ExpenseEditor.link(share, to: payment, in: context)
                dismiss()
            } label: {
                ExpenseRow(expense: payment, showsDate: true)
            }
            .buttonStyle(.plain)
        }
    }
}
