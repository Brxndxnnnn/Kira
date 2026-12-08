import Foundation

/// Home's warning when automatic capture seems to have stopped: no Apple Pay
/// tap or payment notification for `quietDays` days or more. Nothing before
/// capture is set up, because Home shows the set-up prompt then.
struct CaptureWarning: Equatable {
    /// Days without an automatic capture before Kira says something.
    static let quietDays = 3

    let days: Int

    static let symbol = "exclamationmark.arrow.triangle.2.circlepath"
    var title: String { "No payments caught for \(days) days" }
    static let message = "If you've paid with Apple Pay since, check that the Kira automation is still on in Shortcuts."

    init?(lastCapture: Date?, now: Date, calendar: Calendar = .current) {
        guard let lastCapture else { return nil }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: lastCapture), to: calendar.startOfDay(for: now)
        ).day ?? 0
        guard days >= Self.quietDays else { return nil }
        self.days = days
    }
}
