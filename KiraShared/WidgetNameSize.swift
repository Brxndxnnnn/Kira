import UIKit

/// One text size for every category name in the widget. Left to shrink on its
/// own, each name would fit its own row, and a long name beside a big amount
/// came out smaller than a short one: "Groceries" smaller than "Transport".
/// So the size is the largest at which every name shown fits, measured with
/// the font the widget draws in; anything that still doesn't fit is cut short.
nonisolated enum WidgetNameSize {
    static let largest: CGFloat = 13
    static let smallest: CGFloat = 10

    /// - Parameters:
    ///   - rows: each shown row's name and its amount as drawn.
    ///   - roomBesideAmount: the row's width less everything but the name and the amount
    ///     (the dot, the spacing, the gap before the amount).
    static func shared(rows: [(name: String, amount: String)], roomBesideAmount: CGFloat) -> CGFloat {
        guard !rows.isEmpty else { return largest }
        let amountFont = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        let rooms = rows.map { roomBesideAmount - width($0.amount, amountFont) }
        var size = largest
        while size > smallest {
            let font = UIFont.systemFont(ofSize: size, weight: .semibold)
            if zip(rows, rooms).allSatisfy({ width($0.name, font) <= $1 }) { return size }
            size -= 0.5
        }
        return smallest
    }

    private static func width(_ text: String, _ font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}
