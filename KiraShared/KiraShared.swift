import SwiftUI

/// Constants and helpers shared by the app, the widget extension and the
/// notification extension.
nonisolated enum KiraShared {
    /// App Group that holds the data store and the shared preferences.
    static let appGroupID = "group.sg.kiraapp.Kira"

    /// Preferences shared between the app and its extensions. Falls back to the
    /// process's own defaults if the App Group is unavailable.
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroupID) ?? .standard }
}

extension Color {
    /// Kira's teal. Mirrors the app's AccentColor asset, which extensions cannot see.
    static let kiraAccent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.290, green: 0.847, blue: 0.741, alpha: 1)
            : UIColor(red: 0.039, green: 0.541, blue: 0.478, alpha: 1)
    })

    nonisolated init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespacesAndNewlines))
        var value: UInt64 = 0
        guard cleaned.count == 6, Scanner(string: cleaned).scanHexInt64(&value) else {
            self = .gray
            return
        }
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
