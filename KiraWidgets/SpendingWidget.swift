import SwiftUI
import WidgetKit

/// Home-screen and Lock Screen widget: what has been spent so far this month.
struct SpendingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SpendingSnapshotStore.widgetKind, provider: SpendingProvider()) { entry in
            SpendingWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    // Always dark, like the app icon.
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.16, blue: 0.17), Color(red: 0.03, green: 0.03, blue: 0.03)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
        }
        .configurationDisplayName("This Month")
        .description("Your spending so far this month, and where it went.")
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
            medium
        default:
            small
        }
    }

    // MARK: Small: the month, its total and the two biggest categories

    private var small: some View {
        GeometryReader { proxy in
            smallContent(width: proxy.size.width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func smallContent(width: CGFloat) -> some View {
        let lines = Array(snapshot.categories.prefix(2))
        let nameSize = CategoryRankRow.nameSize(lines, currency: snapshot.currencyCode, width: width, compact: true)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                WidgetWordmark(height: 24)
                Spacer(minLength: 0)
                Text(snapshot.monthStart, format: .dateTime.month(.abbreviated))
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
            totalText(size: 36)
            Spacer(minLength: 0)
            if snapshot.categories.isEmpty {
                emptyMessage
            } else {
                VStack(spacing: 8) {
                    ForEach(lines) { line in
                        CategoryRankRow(line: line, largest: largest, currency: snapshot.currencyCode,
                                        compact: true, nameSize: nameSize)
                    }
                }
            }
        }
    }

    // MARK: Medium: the month on the left, three ranked categories on the right

    private var medium: some View {
        GeometryReader { proxy in
            let lines = Array(snapshot.categories.prefix(3))
            // The column right of the divider (1pt, 12pt either side).
            let column = proxy.size.width * 0.58 - 25
            let nameSize = CategoryRankRow.nameSize(lines, currency: snapshot.currencyCode, width: column, compact: false)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetWordmark(height: 26)
                    Spacer(minLength: 0)
                    Text(snapshot.monthStart, format: .dateTime.month(.wide))
                        .font(.caption.weight(.bold))
                        .tracking(1.6)
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    totalText(size: 40)
                    Text(entry.hasData ? paymentCount : "Open Kira to start")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                // The month gets a little under half; the categories need the room.
                .frame(width: proxy.size.width * 0.42, alignment: .leading)

                Rectangle()
                    .fill(.white.opacity(0.1))
                    .frame(width: 1)
                    .padding(.horizontal, 12)

                Group {
                    if snapshot.categories.isEmpty {
                        emptyMessage.frame(maxHeight: .infinity)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(lines) { line in
                                CategoryRankRow(line: line, largest: largest, currency: snapshot.currencyCode,
                                                compact: false, nameSize: nameSize)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Parts

    private func totalText(size: CGFloat) -> some View {
        Text(total)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(.white)
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .contentTransition(.numericText())
    }

    private var emptyMessage: some View {
        Text(entry.hasData ? "Nothing spent yet this month." : "Open Kira to start tracking.")
            .font(.caption)
            .foregroundStyle(.white.opacity(0.45))
    }

    /// The biggest category's share: bars are drawn against it, so the top one fills its track.
    private var largest: Double { snapshot.categories.map(\.fraction).max() ?? 1 }

    private var paymentCount: String {
        snapshot.transactionCount == 1 ? "1 payment" : "\(snapshot.transactionCount) payments"
    }
}

/// The silver "Kira" script, as on the app icon.
private struct WidgetWordmark: View {
    let height: CGFloat

    var body: some View {
        Image("WidgetWordmark")
            .resizable()
            .scaledToFit()
            // The artwork has room around the letters.
            .frame(width: height * 513 / 240 * 1.15, height: height * 1.15)
            .padding(.leading, -height * 0.12)
            .padding(.vertical, -height * 0.075)
            .widgetAccentable()
            .accessibilityLabel("Kira")
    }
}

/// One category: its colour, name and amount, with a bar scaled to the biggest category.
/// The full version adds the category's share of the month.
private struct CategoryRankRow: View {
    let line: SpendingSnapshot.CategoryLine
    let largest: Double
    let currency: String
    let compact: Bool
    /// The same for every row in the widget: see `WidgetNameSize`.
    let nameSize: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: compact ? 6 : 8) {
                Circle()
                    .fill(Color(hex: line.colorHex))
                    .frame(width: compact ? 7 : 8, height: compact ? 7 : 8)
                Text(line.name)
                    .font(.system(size: nameSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                Text(Self.amount(line, currency: currency, compact: compact))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .monospacedDigit()
                    // The amount is never cut short; the name gives way instead.
                    .fixedSize()
                    .layoutPriority(1)
            }
            HStack(spacing: 8) {
                bar
                    .padding(.leading, compact ? 13 : 16)
                if !compact {
                    Text(line.fraction, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .monospacedDigit()
                        .frame(minWidth: 30, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(line.name), \(Money.format(line.total, currency: currency)), \(Int((line.fraction * 100).rounded())) percent")
    }

    static func amount(_ line: SpendingSnapshot.CategoryLine, currency: String, compact: Bool) -> String {
        compact ? Money.formatCompact(line.total, currency: currency) : Money.format(line.total, currency: currency)
    }

    /// One name size for all the rows: the dot, the three gaps and the spacer's
    /// minimum are what the row spends besides the name and the amount.
    static func nameSize(_ lines: [SpendingSnapshot.CategoryLine], currency: String, width: CGFloat, compact: Bool) -> CGFloat {
        let fixed: CGFloat = compact ? 7 + 3 * 6 + 2 : 8 + 3 * 8 + 2
        return WidgetNameSize.shared(
            rows: lines.map { ($0.name, amount($0, currency: currency, compact: compact)) },
            roomBesideAmount: width - fixed
        )
    }

    private var bar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule()
                    .fill(Color(hex: line.colorHex))
                    .frame(width: max(proxy.size.width * line.fraction / max(largest, 0.0001), 4))
            }
        }
        .frame(height: 4)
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
