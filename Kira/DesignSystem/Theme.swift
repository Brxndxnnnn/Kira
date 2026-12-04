import SwiftUI

/// Kira's design tokens. Screens use these instead of literal numbers so that
/// spacing, corner radii and motion stay consistent everywhere.
enum Theme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 36
    }

    enum Radius {
        static let card: CGFloat = 26
        static let control: CGFloat = 16
        static let icon: CGFloat = 12
    }

    enum Motion {
        /// Default spring for layout and state changes.
        static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)
        /// Quick response for touches and selection.
        static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.78)
        /// Slow, soft spring for hero content settling in.
        static let gentle = Animation.spring(response: 0.9, dampingFraction: 0.9)

        /// Timed curve for counting numbers: unlike a spring it lands exactly, with no tail.
        static let countUp = Animation.easeOut(duration: 0.9)

        /// Returns nil when Reduce Motion is on, so state changes apply instantly.
        static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }
    }
}

/// Category and card colours. Mid-tone hues chosen to stay legible on both
/// light and dark backgrounds, stored as hex so they persist in SwiftData.
nonisolated enum Palette {
    static let orange = "#F2994A"
    static let green = "#34B36B"
    static let blue = "#3B82F6"
    static let pink = "#EC5F9B"
    static let yellow = "#E5B429"
    static let red = "#EF5B5B"
    static let purple = "#9B6DF2"
    static let teal = "#22B8CF"
    static let indigo = "#5B6CF0"
    static let slate = "#7C8AA0"
    static let brown = "#B08968"
    static let mint = "#3CCFA4"

    /// Order in which automatically created cards are coloured.
    static let cardColors = [slate, indigo, red, teal, brown, purple, green, blue]

    static let all = [orange, green, blue, pink, yellow, red, purple, teal, indigo, slate, brown, mint]

    /// Spoken name of a palette colour, for VoiceOver.
    static func name(for hex: String) -> String {
        let names = [
            orange: "Orange", green: "Green", blue: "Blue", pink: "Pink", yellow: "Yellow", red: "Red",
            purple: "Purple", teal: "Teal", indigo: "Indigo", slate: "Grey", brown: "Brown", mint: "Mint",
        ]
        return names[hex.uppercased()] ?? "Colour"
    }
}

extension Color {
    /// Page background behind cards.
    static let kiraBackground = Color(.systemGroupedBackground)
    /// Card surface.
    static let kiraSurface = Color(.secondarySystemGroupedBackground)
    /// Subtle fills: tracks, chips, keypad keys.
    static let kiraFill = Color(.tertiarySystemFill)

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

extension Font {
    /// SF Rounded for anything that is a number of dollars.
    static func amount(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    /// Fixed-size rounded font for hero figures; pair with `minimumScaleFactor`.
    static func heroAmount(size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
}

extension View {
    /// Applies an animation tied to `value`, or none when Reduce Motion is on.
    func kiraAnimation<V: Equatable>(_ animation: Animation = Theme.Motion.spring, value: V) -> some View {
        modifier(MotionAwareAnimation(animation: animation, value: value))
    }
}

private struct MotionAwareAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}
