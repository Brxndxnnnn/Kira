import Foundation
import Testing
@testable import Kira

struct CaptureWarningTests {
    private let calendar = TestSupport.calendar
    /// 15 March 2026, noon SGT.
    private let now = TestSupport.date(2026, 3, 15)

    @Test func saysNothingBeforeSetup() {
        #expect(CaptureWarning(lastCapture: nil, now: now, calendar: calendar) == nil)
    }

    @Test func saysNothingWithinTwoDays() {
        let lastCapture = TestSupport.date(2026, 3, 13, hour: 8)
        #expect(CaptureWarning(lastCapture: lastCapture, now: now, calendar: calendar) == nil)
    }

    @Test func warnsAfterThreeQuietDays() throws {
        // Late on the 12th to noon on the 15th counts as three days: whole days, not hours.
        let lastCapture = TestSupport.date(2026, 3, 12, hour: 23)
        let warning = try #require(CaptureWarning(lastCapture: lastCapture, now: now, calendar: calendar))
        #expect(warning.days == 3)
        #expect(warning.title == "No payments caught for 3 days")
    }
}
