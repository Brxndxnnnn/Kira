import SwiftUI
import WidgetKit

/// Home-screen and Lock Screen widget: what has been spent so far this month.
struct SpendingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SpendingSnapshotStore.widgetKind, provider: SpendingProvider()) { entry in
            SpendingWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("This Month")
        .description("Your spending so far this month.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

nonisolated struct SpendingEntry: TimelineEntry {
    let date: Date
    let snapshot: SpendingSnapshot
    /// False until Kira has saved a snapshot for the widget to read.
    var hasData = true
}

nonisolated struct SpendingProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpendingEntry {
        SpendingEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SpendingEntry) -> Void) {
        completion(context.isPreview ? SpendingEntry(date: .now, snapshot: .preview) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SpendingEntry>) -> Void) {
        let now = Date.now
        var entries = [entry(at: now)]
        // Reset to an empty month on the 1st even if Kira is not opened.
        if let rollover = entries[0].snapshot.nextMonthStart(), rollover > now {
            entries.append(entry(at: rollover))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> SpendingEntry {
        guard let saved = SpendingSnapshotStore.read() else {
            return SpendingEntry(date: date, snapshot: .empty(now: date), hasData: false)
        }
        return SpendingEntry(date: date, snapshot: saved.current(now: date))
    }
}

struct SpendingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SpendingEntry

    private var snapshot: SpendingSnapshot { entry.snapshot }
    private var total: String { Money.format(snapshot.total, currency: snapshot.currencyCode) }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("\(total) this month")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text("This month").font(.caption2).foregroundStyle(.secondary)
                Text(total).font(.system(.title2, design: .rounded, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text(paymentCount).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                summaryColumn
                    .frame(maxWidth: .infinity, alignment: .leading)
                categoryColumn
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            summaryColumn
        }
    }

    private var summaryColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(snapshot.monthStart, format: .dateTime.month(.wide))
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.kiraAccent)
                    .widgetAccentable()
                Spacer(minLength: 0)
                if snapshot.reviewCount > 0 {
                    Label("\(snapshot.reviewCount)", systemImage: "exclamationmark.bubble.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.orange)
                        .accessibilityLabel("\(snapshot.reviewCount) to review")
                }
            }
            Spacer(minLength: 0)
            Text(total)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            CategoryBar(categories: snapshot.categories)
                .frame(height: 8)
        }
    }

    private var categoryColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            if snapshot.categories.isEmpty {
                Text(entry.hasData ? "Nothing spent yet this month." : "Open Kira to start tracking.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity, alignment: .center)
            } else {
                ForEach(snapshot.categories.prefix(4)) { line in
                    HStack(spacing: 6) {
                        Circle().fill(Color(hex: line.colorHex)).frame(width: 8, height: 8)
                        Text(line.name).font(.caption).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Money.formatCompact(line.total, currency: snapshot.currencyCode))
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var paymentCount: String {
        snapshot.transactionCount == 1 ? "1 payment" : "\(snapshot.transactionCount) payments"
    }

    /// The line under the total: comparison with last month when there is one.
    private var caption: String {
        if !entry.hasData { return "Open Kira to start" }
        guard let change = snapshot.changePercent, snapshot.transactionCount > 0 else { return paymentCount }
        if change == 0 { return "Same as last month" }
        return change > 0 ? "↑ \(change)% vs last month" : "↓ \(-change)% vs last month"
    }
}

/// Thin stacked bar of the month's categories.
private struct CategoryBar: View {
    let categories: [SpendingSnapshot.CategoryLine]

    var body: some View {
        GeometryReader { proxy in
            let shown = categories.filter { $0.fraction > 0 }
            let spacing: CGFloat = 2
            let available = max(proxy.size.width - spacing * CGFloat(max(shown.count - 1, 0)), 0)
            let sum = max(shown.reduce(0) { $0 + $1.fraction }, 0.0001)
            HStack(spacing: spacing) {
                if shown.isEmpty {
                    Capsule().fill(.quaternary)
                } else {
                    ForEach(shown) { line in
                        Capsule()
                            .fill(Color(hex: line.colorHex))
                            .frame(width: max(available * line.fraction / sum, 3))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

nonisolated extension SpendingSnapshot {
    /// Example data for the widget gallery.
    static let preview = SpendingSnapshot(
        monthStart: Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now,
        total: Decimal(string: "1284.60") ?? 0,
        transactionCount: 42,
        categories: [
            CategoryLine(name: "Food", symbol: "fork.knife", colorHex: "#F2994A", total: 520, fraction: 0.42),
            CategoryLine(name: "Transport", symbol: "tram.fill", colorHex: "#3B82F6", total: 310, fraction: 0.25),
            CategoryLine(name: "Shopping", symbol: "bag.fill", colorHex: "#EC5F9B", total: 260, fraction: 0.21),
            CategoryLine(name: "Bills", symbol: "bolt.fill", colorHex: "#E5B429", total: 150, fraction: 0.12),
        ],
        changePercent: -8,
        reviewCount: 0,
        updatedAt: .now
    )
}
