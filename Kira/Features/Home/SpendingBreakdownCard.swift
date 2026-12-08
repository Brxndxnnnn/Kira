import SwiftUI

/// This month's spending as ranked bars, by category or by card. One card with
/// a switch, so Home doesn't carry two lists that look the same. The longest
/// lists stop at `maxRows`, with the rest summed as Other.
struct SpendingBreakdownCard: View {
    let summary: HomeSummary

    enum Grouping: String, CaseIterable, Identifiable {
        case category = "Category"
        /// Cards, bank accounts, PayLah! and cash: whatever paid.
        case card = "Paid With"
        var id: Self { self }
    }

    /// Rows shown before the rest are summed as Other.
    static let maxRows = 5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grouping: Grouping = .category
    @State private var appeared = false

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            // Centred, not on the text baseline like other section headers: the
            // segmented control redraws as it animates, and lining it up by a
            // baseline read from it can make it wobble.
            HStack {
                Text("Spending")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !summary.cards.isEmpty {
                    Picker("Group by", selection: $grouping) {
                        ForEach(Grouping.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            KiraCard {
                VStack(spacing: Theme.Spacing.l) {
                    // By position, so switching changes each row in place (its bar
                    // slides to the new length) instead of fading every row out
                    // while the new ones fade in, which briefly doubled the card.
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        BreakdownRow(row: row, fraction: appeared ? row.fraction : 0)
                            .transition(.opacity)
                    }
                }
                // Only the rows animate with the app's spring; the control
                // animates itself.
                .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), value: grouping)
            }
        }
        .sensoryFeedback(.selection, trigger: grouping)
        .onAppear {
            withAnimation(Theme.Motion.resolve(Theme.Motion.gentle.delay(0.15), reduceMotion: reduceMotion)) {
                appeared = true
            }
        }
    }

    private var rows: [Row] {
        switch grouping {
        case .category:
            Self.capped(summary.categories.map {
                Row(id: "c." + $0.id, name: $0.name, total: $0.total, fraction: $0.fraction,
                    icon: .category($0.category), color: $0.color)
            })
        case .card:
            Self.capped(summary.cards.map {
                Row(id: "k." + $0.id, name: $0.name, total: $0.total, fraction: $0.fraction,
                    icon: .symbol($0.card?.symbol ?? "banknote.fill"), color: $0.color)
            })
        }
    }

    /// The first `maxRows - 1` rows and everything else as Other, when there are more than `maxRows`.
    static func capped(_ rows: [Row]) -> [Row] {
        guard rows.count > maxRows else { return rows }
        let kept = rows.prefix(maxRows - 1)
        let rest = rows.dropFirst(maxRows - 1)
        let other = Row(
            id: "__other",
            name: "Other",
            total: rest.reduce(Decimal.zero) { $0 + $1.total },
            fraction: rest.reduce(0) { $0 + $1.fraction },
            icon: .symbol("ellipsis"),
            color: Color(.systemGray)
        )
        return Array(kept) + [other]
    }

    struct Row: Identifiable {
        enum Icon {
            case category(Category?)
            case symbol(String)
        }

        let id: String
        let name: String
        let total: Decimal
        let fraction: Double
        let icon: Icon
        let color: Color
    }
}

private struct BreakdownRow: View {
    let row: SpendingBreakdownCard.Row
    let fraction: Double

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            icon
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(row.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    Spacer(minLength: Theme.Spacing.s)
                    Text(Money.format(row.total))
                        .font(.amount(.subheadline))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: row.total.doubleValue))
                }
                ProportionBar(fraction: fraction, color: row.color, height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name), \(Money.format(row.total)), \(row.fraction.formatted(.percent.precision(.fractionLength(0))))")
    }

    @ViewBuilder
    private var icon: some View {
        switch row.icon {
        case .category(let category):
            CategoryIcon(category: category, size: 34)
        case .symbol(let name):
            Image(systemName: name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(row.color)
                .frame(width: 34, height: 34)
                .background(row.color.opacity(0.15), in: .rect(cornerRadius: Theme.Radius.icon, style: .continuous))
        }
    }
}

#if DEBUG
#Preview {
    ScrollView {
        SpendingBreakdownCard(
            summary: HomeSummary(expenses: (try? SampleData.previewContainer.mainContext.fetch(.init())) ?? [])
        )
        .padding()
    }
    .background(Color.kiraBackground)
    .modelContainer(SampleData.previewContainer)
}
#endif
