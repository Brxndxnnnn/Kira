import CoreGraphics
import Foundation

/// The pages of the setup guide, in order. One instruction per page.
///
/// From iOS 27 the guide adds Kira Auto Track, a ready-made shortcut, from its iCloud
/// link: it starts on an Apple Pay tap or on a payment notification and runs Kira's
/// Log Payment action. Shared shortcuts arrive with their triggers switched off, so
/// the guide shows where to turn them on. Before iOS 27 shortcuts can't hold triggers,
/// so the guide builds the Apple Pay (Wallet) automation by hand instead.
///
/// The wording and screenshots follow the Shortcuts app, captured in the Simulator (see
/// scripts/prepare-setup-screenshots.sh). Apple does not document these screens, so they
/// are re-checked on a real device after each major iOS release (see DEVICE_TESTS.md).
nonisolated enum SetupStep: Int, CaseIterable, Identifiable, Sendable {
    // Kira Auto Track, from its link (iOS 27 and later).
    case addShortcut
    case openShortcut
    case turnOnTriggers
    // The Apple Pay automation by hand (before iOS 27).
    case newShortcut
    case tapEdit
    case chooseAutomation
    case chooseWallet
    case runAutomatically
    case findKira
    case addAction
    case mapFields
    case hideShortcutsBanner
    // Kira's own steps, for everyone.
    case notifications
    case verify

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .addShortcut: "Add Kira Auto Track"
        case .openShortcut: "Open it to edit"
        case .turnOnTriggers: "Turn on both Automation switches"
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
        case .verify: "Make a payment"
        }
    }

    var detail: String {
        switch self {
        case .addShortcut:
            "Kira logs payments with a ready-made shortcut. Tap the button below, then Add Shortcut. It covers Apple Pay taps and notifications from Wallet, DBS and your mail app; apps you don't have are skipped."
        case .openShortcut:
            "Shortcuts adds it switched off. Touch and hold Kira Auto Track, tap Edit, then Edit again."
        case .turnOnTriggers:
            "Tap the arrow on each trigger and switch Automation on (some iPhones say Enabled). Leave Notify off, then tap back to save. Bank emails in a mail app other than Gmail, Mail or Outlook? Tap + in the first trigger to add it."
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
        case .verify:
            "Pay for anything with Apple Pay, or send a PayNow or PayLah! transfer. Kira will notice the moment it's logged."
        }
    }

    /// Real screenshots of the Shortcuts app for this step, in tap order. Empty for Kira's own steps.
    var screenshots: [SetupScreenshot] {
        switch self {
        case .addShortcut:
            [SetupScreenshot(
                asset: "SetupLinkAdd",
                // Just the button: the page above it is mostly empty.
                crop: CGRect(x: 0, y: 0.790, width: 1, height: 0.210),
                highlight: CGRect(x: 0.055, y: 0.900, width: 0.890, height: 0.065)
            )]
        case .openShortcut:
            [
                SetupScreenshot(
                    asset: "SetupLinkEditMenu",
                    crop: CGRect(x: 0, y: 0.245, width: 1, height: 0.480),
                    highlight: CGRect(x: 0.080, y: 0.425, width: 0.560, height: 0.052),
                    caption: "In All Shortcuts, touch and hold Kira Auto Track, then tap Edit."
                ),
                SetupScreenshot(
                    asset: "SetupLinkEdit",
                    crop: CGRect(x: 0, y: 0, width: 1, height: 0.320),
                    highlight: CGRect(x: 0.775, y: 0.066, width: 0.195, height: 0.058),
                    caption: "Tap Edit again, in the top corner."
                ),
            ]
        case .turnOnTriggers:
            [
                SetupScreenshot(
                    asset: "SetupLinkTriggersOff",
                    crop: CGRect(x: 0, y: 0.130, width: 1, height: 0.520),
                    highlight: CGRect(x: 0.490, y: 0.328, width: 0.085, height: 0.040),
                    caption: "Both triggers say Automation is turned off. Tap the arrow at the end of the first one."
                ),
                SetupScreenshot(
                    asset: "SetupLinkFirstOn",
                    crop: CGRect(x: 0, y: 0.130, width: 1, height: 0.550),
                    highlight: CGRect(x: 0.040, y: 0.379, width: 0.920, height: 0.049),
                    caption: "Switch Automation on. Leave Notify off."
                ),
                SetupScreenshot(
                    asset: "SetupLinkBothOn",
                    crop: CGRect(x: 0, y: 0.170, width: 1, height: 0.380),
                    highlight: CGRect(x: 0.040, y: 0.426, width: 0.920, height: 0.049),
                    caption: "Tap the arrow after \"tapped\" and switch that Automation on too. Then tap back, top left, to save."
                ),
            ]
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
        case .notifications, .verify:
            []
        }
    }

    /// Steps carried out in the Shortcuts app, where a button to jump there is useful.
    var happensInShortcuts: Bool { !screenshots.isEmpty }

    /// Whether this step adds Kira Auto Track from its link, rather than building by hand.
    var usesLink: Bool { Self.linkSteps.contains(self) }

    /// The steps that most often go wrong and get extra emphasis.
    var isCritical: Bool { self == .runAutomatically || self == .turnOnTriggers }

    static let linkSteps: [SetupStep] = [.addShortcut, .openShortcut, .turnOnTriggers]
    static let manualSteps: [SetupStep] = [
        .newShortcut, .tapEdit, .chooseAutomation, .chooseWallet, .runAutomatically,
        .findKira, .addAction, .mapFields, .hideShortcutsBanner,
    ]

    /// The pages the guide walks through, in order: Kira Auto Track from its link where
    /// shortcuts can hold triggers (iOS 27), otherwise the Apple Pay automation by hand;
    /// then notifications and a test payment.
    static func sequence(linkAvailable: Bool = canAddFromLink) -> [SetupStep] {
        (linkAvailable ? linkSteps : manualSteps) + [.notifications, .verify]
    }

    /// Whether this iPhone can add Kira Auto Track: its triggers need iOS 27.
    static var canAddFromLink: Bool {
        if #available(iOS 27, *) { true } else { false }
    }

    static let shortcutsURL = URL(string: "shortcuts://")!

    /// Kira Auto Track on iCloud. Changing the shortcut means sharing it again and
    /// putting the new link here.
    static let autoTrackURL = URL(string: "https://www.icloud.com/shortcuts/944da308d20a4141a6c05aea09cbd66d")!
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
