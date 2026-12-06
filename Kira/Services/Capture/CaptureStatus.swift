import Foundation
import SwiftData

/// Whether automatic capture appears to be working, judged by the only evidence
/// Kira has: the most recent payment the shortcut delivered. (Kira
/// cannot see whether the automation exists in Shortcuts.)
nonisolated enum CaptureStatus: Equatable, Sendable {
    case notSetUp
    case active(lastCapture: Date)

    init(lastCapture: Date?) {
        self = lastCapture.map { .active(lastCapture: $0) } ?? .notSetUp
    }

    var isSetUp: Bool { self != .notSetUp }

    /// "Not set up yet", "Last captured just now", "Last captured 2h ago", "Last captured 3 Dec".
    func text(now: Date = .now, calendar: Calendar = .current) -> String {
        guard case .active(let date) = self else { return "Not set up yet" }
        let seconds = max(0, now.timeIntervalSince(date))
        let ago: String
        switch seconds {
        case ..<60: ago = "just now"
        case ..<3600: ago = "\(Int(seconds / 60))m ago"
        case ..<86_400: ago = "\(Int(seconds / 3600))h ago"
        case ..<(86_400 * 7): ago = "\(Int(seconds / 86_400))d ago"
        default:
            let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
            var style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            if !sameYear { style = style.year() }
            style.timeZone = calendar.timeZone
            style.locale = Money.locale
            ago = date.formatted(style)
        }
        return "Last captured \(ago)"
    }

    /// Fetches only the newest automatic capture: an Apple Pay tap or a payment
    /// notification, not an entry added by hand or through Siri.
    @MainActor
    static var latestCaptureDescriptor: FetchDescriptor<Expense> {
        let manual = ExpenseSource.manual.rawValue
        let siri = ExpenseSource.siri.rawValue
        var descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.sourceRaw != manual && $0.sourceRaw != siri },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return descriptor
    }
}

extension Expense {
    /// What to do about an entry waiting for review, as short instructions that
    /// all read the same way: "Add the amount", "Add where you paid".
    var reviewIssues: [String] {
        guard needsReview else { return [] }
        var issues: [String] = []
        if amount < 0 { issues.append("Check the amount") }
        if amount == 0 { issues.append("Add the amount") }
        if !hasMerchant { issues.append("Add where you paid") }
        return issues.isEmpty ? ["Needs a look"] : issues
    }

    /// Why the entry is waiting, in a sentence, for every entry in Review. The
    /// capture's raw text stays folded away behind "What Kira received".
    var reviewExplanation: String? {
        guard needsReview else { return nil }
        if isAwaitingAmount {
            return "We noticed a \(source.label) transfer, but its notification doesn't say how much. Add the amount from \(source.label)'s email or the app."
        }
        let from = source == .manual ? "This entry" : source.label
        switch (amount, hasMerchant) {
        case (..<0, _):
            return "The amount came through below zero, which usually means a refund. Check it before saving."
        case (0, false):
            return "\(from) didn't pass on the amount or where you paid. You'll find both in Wallet or your bank app."
        case (0, true):
            return "\(from) didn't pass on the amount. You'll find it in Wallet or your bank app."
        case (_, false):
            return "\(from) didn't say where you paid. Add it, or confirm the payment as it is."
        default:
            return "Something about this payment didn't look right. Check it, then confirm."
        }
    }

    private var hasMerchant: Bool { !merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// An entry can be confirmed as-is once it has a real amount; otherwise it must be fixed first.
    var canConfirmAsIs: Bool { amount > 0 }
}
