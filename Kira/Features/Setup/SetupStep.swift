import CoreGraphics
import Foundation

/// The pages of the setup guide, in order. One instruction per page.
///
/// The wording and screenshots follow the Shortcuts app on iOS 27, captured in the
/// Simulator (see scripts/prepare-setup-screenshots.sh). Apple does not document these
/// screens, so they are re-checked on a real device after each major iOS release
/// (see DEVICE_TESTS.md).
nonisolated enum SetupStep: Int, CaseIterable, Identifiable, Sendable {
    case newShortcut
    case tapEdit
    case chooseAutomation
    case chooseWallet
    case runAutomatically
    case findKira
    case addAction
    case mapFields
    case hideShortcutsBanner
    case notifications
    case video
    case verify

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .newShortcut: "Open Shortcuts and tap +"
        case .tapEdit: "Tap Edit"
        case .chooseAutomation: "Tap Automation"
        case .chooseWallet: "Choose Wallet"
        case .runAutomatically: "Keep Automation on"
        case .findKira: "Find Kira"
        case .addAction: "Tap Log Apple Pay Transaction"
        case .mapFields: "Fill in the three fields"
        case .hideShortcutsBanner: "Turn off Show When Run"
        case .notifications: "Get a quiet confirmation"
        case .video: "Watch it done"
        case .verify: "Make a payment"
        }
    }

    var detail: String {
        switch self {
        case .newShortcut:
            "Kira logs payments through an automation in Apple's Shortcuts app. You set it up once. Open Shortcuts and tap + at the bottom of All Shortcuts."
        case .tapEdit:
            "Skip the Describe a Shortcut box and tap Edit in the top corner."
        case .chooseAutomation:
            "It's the first button above the list of actions. It lists the things that can start a shortcut on their own."
        case .chooseWallet:
            "Scroll down to Apps and tap Wallet. The shortcut now starts with \"When Any Card is tapped\"."
        case .runAutomatically:
            "Tap the arrow after \"tapped\". Automation must stay on, or nothing is logged on its own. Leave Notify off and keep Any Card, Any Category and Any Merchant."
        case .findKira:
            "Swipe up on the panel at the bottom to see all your apps, then tap Kira."
        case .addAction:
            "It's under Capture. Kira's action is added below the Wallet trigger."
        case .mapFields:
            "Each field takes a detail of the payment from the Wallet trigger. Swipe through the pictures for the taps."
        case .hideShortcutsBanner:
            "Tap the arrow at the end of Kira's action and switch off Show When Run, so Shortcuts doesn't show its own banner each time. Then tap the back button to save."
        case .notifications:
            "Kira can show a silent notification each time a payment is logged, so you know it worked. You can switch this off in Settings at any time."
        case .video:
            "Not sure you got every step? This short video walks through the whole setup in the Shortcuts app, from start to finish."
        case .verify:
            "Pay for anything with Apple Pay. Kira will notice the moment it's logged."
        }
    }

    /// Real screenshots of the Shortcuts app for this step, in tap order. Empty for Kira's own steps.
    var screenshots: [SetupScreenshot] {
        switch self {
        case .newShortcut:
            [SetupScreenshot(
                asset: "SetupNewShortcut",
                crop: CGRect(x: 0, y: 0.487, width: 1, height: 0.513),
                highlight: CGRect(x: 0.410, y: 0.881, width: 0.173, height: 0.079)
            )]
        case .tapEdit:
            [SetupScreenshot(
                asset: "SetupEdit",
                crop: CGRect(x: 0, y: 0, width: 1, height: 0.503),
                highlight: CGRect(x: 0.795, y: 0.071, width: 0.169, height: 0.050)
            )]
        case .chooseAutomation:
            [SetupScreenshot(
                asset: "SetupAutomation",
                crop: CGRect(x: 0, y: 0.437, width: 1, height: 0.497),
                highlight: CGRect(x: 0.058, y: 0.576, width: 0.338, height: 0.046)
            )]
        case .chooseWallet:
            [SetupScreenshot(
                asset: "SetupWallet",
                crop: CGRect(x: 0, y: 0.437, width: 1, height: 0.497),
                highlight: CGRect(x: 0.047, y: 0.619, width: 0.906, height: 0.071)
            )]
        case .runAutomatically:
            [SetupScreenshot(
                asset: "SetupTriggerOptions",
                // Stops above Kira's action, which isn't added yet at this point.
                crop: CGRect(x: 0, y: 0, width: 1, height: 0.475),
                highlight: CGRect(x: 0.040, y: 0.354, width: 0.921, height: 0.104)
            )]
        case .findKira:
            [SetupScreenshot(
                asset: "SetupFindKira",
                crop: CGRect(x: 0, y: 0.503, width: 1, height: 0.497),
                highlight: CGRect(x: 0.043, y: 0.861, width: 0.924, height: 0.079)
            )]
        case .addAction:
            [SetupScreenshot(
                asset: "SetupKiraAction",
                crop: CGRect(x: 0, y: 0, width: 1, height: 0.470),
                highlight: CGRect(x: 0.047, y: 0.204, width: 0.906, height: 0.065)
            )]
        case .mapFields:
            [
                SetupScreenshot(
                    asset: "SetupFieldAmount",
                    crop: CGRect(x: 0, y: 0, width: 1, height: 0.470),
                    highlight: CGRect(x: 0.259, y: 0.286, width: 0.212, height: 0.038),
                    caption: "Tap Amount."
                ),
                SetupScreenshot(
                    asset: "SetupSelectVariable",
                    // Just the bar: on a phone it sits on top of the keyboard.
                    crop: CGRect(x: 0, y: 0.810, width: 1, height: 0.190),
                    highlight: CGRect(x: 0.047, y: 0.929, width: 0.360, height: 0.050),
                    caption: "Tap Select Variable, just above the keyboard."
                ),
                SetupScreenshot(
                    asset: "SetupTransaction",
                    crop: CGRect(x: 0, y: 0, width: 1, height: 0.503),
                    highlight: CGRect(x: 0.342, y: 0.308, width: 0.327, height: 0.036),
                    caption: "Tap Transaction, under the Wallet trigger."
                ),
                SetupScreenshot(
                    asset: "SetupTransactionProperty",
                    crop: CGRect(x: 0, y: 0.465, width: 1, height: 0.535),
                    highlight: CGRect(x: 0.061, y: 0.882, width: 0.878, height: 0.056),
                    caption: "Tap the blue Transaction you just added, then choose Amount."
                ),
                SetupScreenshot(
                    asset: "SetupFieldsMapped",
                    crop: CGRect(x: 0, y: 0, width: 1, height: 0.470),
                    highlight: CGRect(x: 0.040, y: 0.273, width: 0.921, height: 0.139),
                    caption: "Do the same for Merchant (choose Merchant) and Card (choose Card or Pass)."
                ),
            ]
        case .hideShortcutsBanner:
            [SetupScreenshot(
                asset: "SetupShowWhenRun",
                crop: CGRect(x: 0, y: 0, width: 1, height: 0.503),
                highlight: CGRect(x: 0.040, y: 0.411, width: 0.921, height: 0.056)
            )]
        case .notifications, .video, .verify:
            []
        }
    }

    /// Steps carried out in the Shortcuts app, where a button to jump there is useful.
    var happensInShortcuts: Bool { rawValue <= SetupStep.hideShortcutsBanner.rawValue }

    /// The step that most often goes wrong and gets extra emphasis.
    var isCritical: Bool { self == .runAutomatically }

    var next: SetupStep? { SetupStep(rawValue: rawValue + 1) }
    var previous: SetupStep? { SetupStep(rawValue: rawValue - 1) }

    static let shortcutsURL = URL(string: "shortcuts://")!

    /// The walkthrough video shown on the `video` step, bundled with the app.
    /// Nil until a `SetupGuide.mp4` is added to the app target.
    static var videoURL: URL? { Bundle.main.url(forResource: "SetupGuide", withExtension: "mp4") }
}

/// One screenshot of the Shortcuts app, with the part worth showing and the thing to tap.
/// Rectangles are fractions of the full screenshot (0...1 on each axis, origin top left),
/// so they hold however large the image is drawn.
nonisolated struct SetupScreenshot: Hashable, Sendable {
    /// Image name in the asset catalog.
    let asset: String
    /// The part of the screenshot to show.
    let crop: CGRect
    /// The control to tap, outlined in the guide. Must lie inside `crop`.
    let highlight: CGRect
    /// What to do on this screen, when a step needs more than one.
    var caption: String?

    /// Height of the full screenshot as a multiple of its width (iPhone 18 Pro, portrait).
    static let aspectRatio: CGFloat = 2622.0 / 1206.0
}
