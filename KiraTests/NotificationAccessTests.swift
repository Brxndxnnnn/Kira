import Testing
import UserNotifications
@testable import Kira

struct NotificationAccessTests {
    @Test func readsWhatIOSAllows() {
        #expect(NotificationAccess(.notDetermined) == .notAsked)
        #expect(NotificationAccess(.denied) == .denied)
        #expect(NotificationAccess(.authorized) == .allowed)
        #expect(NotificationAccess(.provisional) == .allowed)
    }

    @Test func asksOnceCaptureWorksButNeverOverTheGuide() {
        // A restored or reinstalled Kira that skipped the setup guide: ask.
        #expect(NotificationAccess.shouldAsk(.notAsked, confirmationsOn: true, hasAutomaticCaptures: true, isGuiding: false))
        // Not before capture works, not over onboarding or the guide, not when switched off, not twice.
        #expect(!NotificationAccess.shouldAsk(.notAsked, confirmationsOn: true, hasAutomaticCaptures: false, isGuiding: false))
        #expect(!NotificationAccess.shouldAsk(.notAsked, confirmationsOn: true, hasAutomaticCaptures: true, isGuiding: true))
        #expect(!NotificationAccess.shouldAsk(.notAsked, confirmationsOn: false, hasAutomaticCaptures: true, isGuiding: false))
        #expect(!NotificationAccess.shouldAsk(.denied, confirmationsOn: true, hasAutomaticCaptures: true, isGuiding: false))
    }

    @Test func homeWarnsOnlyWhenNotificationsAreWantedButBlocked() {
        #expect(NotificationAccess.homeWarns(.denied, confirmationsOn: true, hasAutomaticCaptures: true))
        #expect(!NotificationAccess.homeWarns(.denied, confirmationsOn: false, hasAutomaticCaptures: true))
        #expect(!NotificationAccess.homeWarns(.denied, confirmationsOn: true, hasAutomaticCaptures: false))
        #expect(!NotificationAccess.homeWarns(.allowed, confirmationsOn: true, hasAutomaticCaptures: true))
    }

    @MainActor
    @Test func settingsSaysWhyNothingArrives() {
        #expect(SettingsView.captureFooter(confirmationsOn: true, access: .notAsked).hasPrefix("Kira hasn't been allowed"))
        #expect(SettingsView.captureFooter(confirmationsOn: true, access: .denied).hasPrefix("Notifications are off"))
        #expect(SettingsView.captureFooter(confirmationsOn: true, access: .allowed).contains("asks what a transfer was for"))
        #expect(SettingsView.captureFooter(confirmationsOn: false, access: .denied).hasPrefix("Confirm Each Payment"))
    }
}
