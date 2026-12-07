import SwiftUI

/// One day in full: a large ring, the status in words, every payment grouped by
/// category, and money received listed apart without counting towards the total.
/// Uncategorised payments ask to be sorted, which is what feeds the rules that
/// categorise future ones.
struct DaySpendSheet: View {
    let date: Date
    let summary: DaySpendSummary?
    let entries: [Expense]

    @Environment(\.dismiss) private var dismiss

    private var spent: [Expense] { entries.filter { !$0.isReceived } }
    private var received: [Expense] { entries.filter(\.isReceived) }

    /// Categories largest first; uncategorised last.
    private var groups: [(name: String, color: Color, total: Decimal, expenses: [Expense])] {
        Dictionary(grouping: spent) { $0.category?.name ?? "" }
            .map { _, list in
                (list[0].category.displayName, list[0].category.displayColor,
                 list.filter { $0.currencyCode == Money.homeCurrency }.reduce(Decimal.zero) { $0 + $1.amount }, list)
            }
            .sorted { lhs, rhs in
                let lhsNone = lhs.expenses[0].category == nil, rhsNone = rhs.expenses[0].category == nil
                if lhsNone != rhsNone { return rhsNone }
                return (lhs.total, rhs.name) > (rhs.total, lhs.name)
            }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
                        .listRowBackground(Color.clear)
                }

                ForEach(groups, id: \.name) { group in
                    Section {
                        ForEach(group.expenses) { expense in
                            NavigationLink(value: expense) {
                                VStack(alignment: .leading, spacing: 4) {
                                    ExpenseRow(expense: expense)
                                    if expense.category == nil {
                                        Label("Uncategorised: tap to choose a category", systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Circle().fill(group.color).frame(width: 8, height: 8)
                            Text(group.name)
                            Spacer()
                            Text(Money.format(group.total)).monospacedDigit()
                        }
                    }
                }

                if !received.isEmpty {
                    Section {
                        ForEach(received) { expense in
                            NavigationLink(value: expense) { ExpenseRow(expense: expense) }
                        }
                    } header: {
                        Text("Money received (not counted)")
                    } footer: {
                        Text("Money in, such as a friend paying you back, isn't spending, so it's not in the ring.")
                    }
                }
            }
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: Expense.self) { expense in
                ExpenseDetailView(expense: expense)
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        VStack(spacing: Theme.Spacing.m) {
            ZStack {
                SpendRing(segments: summary?.segments ?? [], fill: summary?.fillFraction ?? 0,
                          hasDenominator: summary?.denominator.amount != nil, lineWidth: 14)
                VStack(spacing: 2) {
                    Text(Money.format(summary?.totalSpend ?? 0))
                        .font(.amount(.title2, weight: .bold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    if let status = summary?.status {
                        Text(statusShort(status))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(status.color)
                    }
                }
                .padding(Theme.Spacing.xl)
            }
            .frame(width: 170, height: 170)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary?.accessibilityLabel() ?? "Nothing spent")

            if let phrase = summary?.statusPhrase {
                Text(phrase.prefix(1).uppercased() + phrase.dropFirst())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(summary?.status?.color ?? .primary)
            }
            if let explanation = summary?.denominator.explanation() {
                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let foreign = summary?.foreignCount, foreign > 0 {
                Text("\(foreign) payment\(foreign == 1 ? "" : "s") in another currency not counted in the ring.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// "18% over" under the amount in the ring.
    private func statusShort(_ status: BudgetStatus) -> String {
        guard let summary else { return "" }
        let percent = Int((abs(summary.fillFraction - 1) * 100).rounded())
        switch status {
        case .over: return "\(percent)% over"
        case .near, .under: return percent == 0 ? "about usual" : "\(percent)% under"
        }
    }
}
