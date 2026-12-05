import Foundation
import SwiftData
import WidgetKit

/// Keeps the home-screen widget's snapshot in step with the data store.
enum SpendingSnapshotWriter {
    /// How many categories the widget can show.
    static let categoryLimit = 4

    /// Builds the snapshot from a list of expenses. Pure, so it can be unit tested.
    static func snapshot(
        expenses: [Expense],
        reviewCount: Int,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> SpendingSnapshot {
        let summary = HomeSummary(expenses: expenses, now: now, calendar: calendar)
        let change: Int? = switch summary.change {
        case .up(let percent): percent
        case .down(let percent): -percent
        case .same: 0
        case nil: nil
        }
        return SpendingSnapshot(
            monthStart: summary.monthStart,
            total: summary.total,
            transactionCount: summary.transactionCount,
            categories: summary.categories.prefix(categoryLimit).map {
                SpendingSnapshot.CategoryLine(
                    name: $0.name,
                    symbol: $0.category.displaySymbol,
                    colorHex: $0.category?.colorHex ?? Palette.slate,
                    total: $0.total,
                    fraction: $0.fraction
                )
            },
            changePercent: change,
            reviewCount: reviewCount,
            updatedAt: now
        )
    }

    /// Recomputes the snapshot from the store, saves it for the widget and asks
    /// the widget to redraw. Returns what it wrote.
    @discardableResult
    static func refresh(
        from context: ModelContext,
        now: Date = .now,
        defaults: UserDefaults = KiraShared.defaults,
        reloadWidgets: Bool = true
    ) -> SpendingSnapshot {
        let windowStart = HomeSummary.windowStart(now: now)
        let recent = (try? context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.date >= windowStart }))) ?? []
        let needsReview = ExpenseStatus.needsReview.rawValue
        let reviewCount = (try? context.fetchCount(FetchDescriptor<Expense>(predicate: #Predicate { $0.statusRaw == needsReview }))) ?? 0

        let snapshot = snapshot(expenses: recent, reviewCount: reviewCount, now: now)
        if SpendingSnapshotStore.read(from: defaults) != snapshot {
            SpendingSnapshotStore.write(snapshot, to: defaults)
        }
        if reloadWidgets {
            WidgetCenter.shared.reloadTimelines(ofKind: SpendingSnapshotStore.widgetKind)
        }
        return snapshot
    }
}

extension PaymentSummary {
    /// The summary shown for a capture, with the month's total after it.
    init(result: CaptureResult, snapshot: SpendingSnapshot) {
        let expense = result.expense
        self.init(
            merchant: expense.merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : expense.displayMerchant,
            amount: expense.amount > 0 ? expense.formattedAmount : "",
            category: expense.category.displayName,
            symbol: expense.category.displaySymbol,
            colorHex: expense.category?.colorHex ?? Palette.slate,
            card: expense.card?.displayName,
            monthTotal: Money.format(snapshot.total, currency: snapshot.currencyCode),
            needsReview: result.outcome == .needsReview
        )
    }
}
