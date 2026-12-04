import Foundation

/// The pages of the setup guide, in order. One instruction per page.
///
/// The wording follows the Shortcuts app as described in public guides; Apple
/// does not document these screens, so labels are checked on a real device
/// (see DEVICE_TESTS.md) and phrased to tolerate small differences between iOS versions.
nonisolated enum SetupStep: Int, CaseIterable, Identifiable, Sendable {
    case openShortcuts
    case newAutomation
    case chooseTransaction
    case selectCards
    case runImmediately
    case addAction
    case mapFields
    case notifications
    case verify

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .openShortcuts: "Open Shortcuts and tap Automation"
        case .newAutomation: "Tap + to start a new automation"
        case .chooseTransaction: "Choose Transaction"
        case .selectCards: "Select your cards"
        case .runImmediately: "Choose Run Immediately"
        case .addAction: "Add Kira's action"
        case .mapFields: "Fill in the three fields"
        case .notifications: "Get a quiet confirmation"
        case .verify: "Make a payment"
        }
    }

    var detail: String {
        switch self {
        case .openShortcuts:
            "Kira logs payments through an automation in Apple's Shortcuts app. You set it up once. Open Shortcuts, then tap Automation at the bottom of the screen."
        case .newAutomation:
            "It's in the top corner of the Automation screen. If this is your first automation, tap New Automation instead."
        case .chooseTransaction:
            "Scroll the list of triggers or search for it. On some versions of iOS it is called Wallet."
        case .selectCards:
            "Tap Card and tick every card you pay with. Leave all the categories selected so nothing is missed."
        case .runImmediately:
            "This is the step that matters. With Run After Confirmation, iOS asks you every single time and nothing is logged on its own. Then tap Next."
        case .addAction:
            "Choose New Blank Automation, tap the search field, type Kira and pick Log Apple Pay Transaction."
        case .mapFields:
            "Tap Merchant and choose Shortcut Input, then tap it again and pick Merchant. Do the same for Amount and for Card. Then tap Done."
        case .notifications:
            "Kira can show a silent notification each time a payment is logged, so you know it worked. You can switch this off in Settings at any time."
        case .verify:
            "Pay for anything with Apple Pay. Kira will notice the moment it's logged."
        }
    }

    /// Steps carried out in the Shortcuts app, where a button to jump there is useful.
    var happensInShortcuts: Bool { rawValue <= SetupStep.mapFields.rawValue }

    /// The step that most often goes wrong and gets extra emphasis.
    var isCritical: Bool { self == .runImmediately }

    var next: SetupStep? { SetupStep(rawValue: rawValue + 1) }
    var previous: SetupStep? { SetupStep(rawValue: rawValue - 1) }

    static let shortcutsURL = URL(string: "shortcuts://")!
}
