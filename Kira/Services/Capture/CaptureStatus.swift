import Foundation
import SwiftData

/// Whether automatic capture appears to be working, judged by the only evidence
/// Kira has: the most recent payment the Wallet automation delivered. (Kira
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

    /// Fetches only the newest Apple Pay capture.
    @MainActor
    static var latestCaptureDescriptor: FetchDescriptor<Expense> {
        let source = ExpenseSource.applePay.rawValue
        var descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.sourceRaw == source },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return descriptor
    }
}

extension Expense {
    /// Why this entry is waiting for review, in the user's terms.
    var reviewIssues: [String] {
        guard needsReview else { return [] }
        if isAwaitingAmount { return ["Add the amount"] }
        var issues: [String] = []
        if amount <= 0 { issues.append(amount < 0 ? "Negative amount" : "Amount missing") }
        if merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("Merchant missing") }
        return issues.isEmpty ? ["Needs a look"] : issues
    }

    /// What to tell the user about an entry waiting for review, when Kira knows more
    /// than "something couldn't be read".
    var reviewExplanation: String? {
        guard isAwaitingAmount else { return nil }
        return "We noticed a \(source.label) transfer, but its notification doesn't say how much. Add the amount from \(source.label)'s email or the app."
    }

    /// An entry can be confirmed as-is once it has a real amount; otherwise it must be fixed first.
    var canConfirmAsIs: Bool { amount > 0 }
}
