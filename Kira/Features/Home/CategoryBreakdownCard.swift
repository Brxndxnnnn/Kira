import Charts
import SwiftUI

/// Donut of this month's spending by category, with a tappable legend.
/// Touching a sector (or a legend row) focuses that category.
struct CategoryBreakdownCard: View {
    let summary: HomeSummary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: String?
    @State private var touchedValue: Double?
    /// 0 -> 1 sweep that draws the donut in.
    @State private var progress: Double = 0

    private var slices: [HomeSummary.CategorySlice] { summary.categories }
    private var selected: HomeSummary.CategorySlice? { slices.first { $0.id == selectedID } }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            SectionHeader("By Category")
            KiraCard {
                VStack(spacing: Theme.Spacing.xl) {
                    chart
                        .frame(height: 220)
                        .padding(.top, Theme.Spacing.s)
                    legend
                }
            }
        }
        .onAppear {
            withAnimation(Theme.Motion.resolve(.spring(response: 1.0, dampingFraction: 0.85), reduceMotion: reduceMotion)) {
                progress = 1
            }
        }
        .onChange(of: touchedValue) { _, value in
            guard let value, let slice = slice(at: value) else { return }
            select(slice.id)
        }
        .onChange(of: slices.map(\.id)) { _, ids in
            if let selectedID, !ids.contains(selectedID) { self.selectedID = nil }
        }
        .sensoryFeedback(.selection, trigger: selectedID)
    }

    private var chart: some View {
        Chart {
            ForEach(slices) { slice in
                SectorMark(
                    angle: .value("Amount", slice.total.doubleValue * progress),
                    innerRadius: .ratio(0.7),
                    outerRadius: .ratio(selectedID == slice.id ? 1.0 : 0.93),
                    angularInset: 1.5
                )
                .cornerRadius(6)
                .foregroundStyle(slice.color.gradient)
                .opacity(selectedID == nil || selectedID == slice.id ? 1 : 0.3)
                .accessibilityLabel(slice.name)
                .accessibilityValue(Money.format(slice.total))
            }
            // Transparent remainder so the coloured sectors sweep in from zero.
            if progress < 1 {
                SectorMark(
                    angle: .value("Amount", summary.total.doubleValue * (1 - progress)),
                    innerRadius: .ratio(0.7),
                    outerRadius: .ratio(0.93)
                )
                .foregroundStyle(.clear)
                .accessibilityHidden(true)
            }
        }
        .chartLegend(.hidden)
        .chartAngleSelection(value: $touchedValue)
        // Charts traps (NaN angle) when it animates a sector being added or removed,
        // e.g. the first expense in a new category. Redraw those changes without
        // animation; amount changes to existing sectors still animate.
        .transaction(value: slices.map(\.id)) { $0.animation = nil }
        .chartBackground { _ in centerLabel }
    }

    private var centerLabel: some View {
        VStack(spacing: 2) {
            Text(selected?.name ?? "Total")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(Money.format(selected?.total ?? summary.total))
                .font(.amount(.title2, weight: .bold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .contentTransition(.numericText(value: (selected?.total ?? summary.total).doubleValue))
            if let selected {
                Text("\(percent(selected.fraction)) · \(selected.count) \(selected.count == 1 ? "payment" : "payments")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: 130)
        .accessibilityElement(children: .combine)
    }

    private var legend: some View {
        VStack(spacing: Theme.Spacing.m) {
            ForEach(slices) { slice in
                Button {
                    select(selectedID == slice.id ? nil : slice.id)
                } label: {
                    HStack(spacing: Theme.Spacing.m) {
                        CategoryIcon(category: slice.category, size: 34)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(slice.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: Theme.Spacing.s)
                                Text(Money.format(slice.total))
                                    .font(.amount(.subheadline))
                                    .foregroundStyle(.primary)
                                    .monospacedDigit()
                            }
                            ProportionBar(fraction: slice.fraction * progress, color: slice.color, height: 5)
                        }
                    }
                    .opacity(selectedID == nil || selectedID == slice.id ? 1 : 0.45)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(slice.name), \(Money.format(slice.total)), \(percent(slice.fraction))")
                .accessibilityAddTraits(selectedID == slice.id ? .isSelected : [])
            }
        }
    }

    private func select(_ id: String?) {
        withAnimation(Theme.Motion.resolve(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
            selectedID = id
        }
    }

    /// Maps a value along the donut's circumference back to its sector.
    private func slice(at value: Double) -> HomeSummary.CategorySlice? {
        var running = 0.0
        for slice in slices {
            running += slice.total.doubleValue
            if value <= running { return slice }
        }
        return slices.last
    }

    private func percent(_ fraction: Double) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)))
    }
}

#if DEBUG
#Preview {
    ScrollView {
        CategoryBreakdownCard(
            summary: HomeSummary(expenses: (try? SampleData.previewContainer.mainContext.fetch(.init())) ?? [])
        )
        .padding()
    }
    .background(Color.kiraBackground)
    .modelContainer(SampleData.previewContainer)
}
#endif
