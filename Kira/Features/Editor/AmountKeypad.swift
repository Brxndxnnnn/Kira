import SwiftUI

/// Large 3×4 number pad that edits an `AmountEntry`.
struct AmountKeypad: View {
    @Binding var entry: AmountEntry
    /// Called when a key press is refused (digit limit reached, second decimal point).
    var onRejected: () -> Void = {}

    @State private var pressCount = 0

    private enum Key: Hashable {
        case digit(Int)
        case separator
        case delete
    }

    private let keys: [Key] = [
        .digit(1), .digit(2), .digit(3),
        .digit(4), .digit(5), .digit(6),
        .digit(7), .digit(8), .digit(9),
        .separator, .digit(0), .delete,
    ]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.s), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.s) {
            ForEach(keys, id: \.self) { key in
                Button {
                    press(key)
                } label: {
                    label(for: key)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(KeypadKeyStyle(isPlain: key == .delete))
                .buttonRepeatBehavior(key == .delete ? .enabled : .disabled)
                .accessibilityLabel(accessibilityLabel(for: key))
            }
        }
        // Keys are a fixed height and already large; the digits stop growing with them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.impact(weight: .light), trigger: pressCount)
    }

    @ViewBuilder
    private func label(for key: Key) -> some View {
        switch key {
        case .digit(let digit):
            Text("\(digit)").font(.system(.title, design: .rounded, weight: .medium))
        case .separator:
            Text(".").font(.system(.title, design: .rounded, weight: .bold))
        case .delete:
            Image(systemName: "delete.left.fill").font(.title2)
        }
    }

    private func accessibilityLabel(for key: Key) -> String {
        switch key {
        case .digit(let digit): "\(digit)"
        case .separator: "Decimal point"
        case .delete: "Delete"
        }
    }

    private func press(_ key: Key) {
        let accepted: Bool
        switch key {
        case .digit(let digit): accepted = entry.append(digit: digit)
        case .separator: accepted = entry.appendDecimalSeparator()
        case .delete:
            entry.deleteLast()
            accepted = true
        }
        if accepted { pressCount += 1 } else { onRejected() }
    }
}

private struct KeypadKeyStyle: ButtonStyle {
    let isPlain: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                isPlain ? AnyShapeStyle(.clear) : AnyShapeStyle(Color.kiraSurface),
                in: .rect(cornerRadius: Theme.Radius.control, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
            .contentShape(.rect)
    }
}

#if DEBUG
#Preview {
    @Previewable @State var entry = AmountEntry()
    VStack {
        Text(entry.display()).font(.heroAmount(size: 56))
        AmountKeypad(entry: $entry)
    }
    .padding()
    .background(Color.kiraBackground)
}
#endif
