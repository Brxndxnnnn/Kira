import SwiftUI

/// Row of colour dots for choosing a category or card colour.
struct ColorSwatchPicker: View {
    @Binding var selection: String
    var colors: [String] = Palette.all

    private let columns = [GridItem(.adaptive(minimum: 44), spacing: Theme.Spacing.s)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.s) {
            ForEach(colors, id: \.self) { hex in
                let isSelected = hex.caseInsensitiveCompare(selection) == .orderedSame
                Button {
                    selection = hex
                } label: {
                    Circle()
                        .fill(Color(hex: hex).gradient)
                        .frame(width: 34, height: 34)
                        .overlay {
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(.white)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .padding(4)
                        .overlay {
                            Circle().strokeBorder(Color(hex: hex), lineWidth: isSelected ? 2 : 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Palette.name(for: hex))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .kiraAnimation(Theme.Motion.snappy, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Grid of SF Symbols for choosing a category icon.
struct SymbolPicker: View {
    @Binding var selection: String
    let color: Color

    /// Symbols offered for categories. All exist on iOS 18 (checked by a unit test).
    nonisolated static let symbols = [
        "fork.knife", "cup.and.saucer.fill", "wineglass.fill", "basket.fill", "cart.fill", "bag.fill",
        "tshirt.fill", "gift.fill", "tram.fill", "bus.fill", "car.fill", "fuelpump.fill",
        "airplane", "bed.double.fill", "house.fill", "bolt.fill", "wifi", "phone.fill",
        "cross.case.fill", "pills.fill", "heart.fill", "dumbbell.fill", "sparkles", "scissors",
        "popcorn.fill", "gamecontroller.fill", "music.note", "film.fill", "book.fill", "graduationcap.fill",
        "pawprint.fill", "leaf.fill", "wrench.and.screwdriver.fill", "briefcase.fill", "creditcard.fill", "banknote.fill",
        "figure.and.child.holdinghands", "star.fill", "tag.fill", "square.grid.2x2.fill",
    ]

    private let columns = [GridItem(.adaptive(minimum: 48), spacing: Theme.Spacing.s)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.s) {
            ForEach(Self.symbols, id: \.self) { symbol in
                let isSelected = symbol == selection
                Button {
                    selection = symbol
                } label: {
                    Image(systemName: symbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isSelected ? color : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(
                            isSelected ? AnyShapeStyle(color.opacity(0.18)) : AnyShapeStyle(Color.kiraFill),
                            in: .rect(cornerRadius: Theme.Radius.icon, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(symbol.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(of: ".", with: " "))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .kiraAnimation(Theme.Motion.snappy, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

#if DEBUG
#Preview {
    @Previewable @State var color = Palette.orange
    @Previewable @State var symbol = "fork.knife"
    Form {
        ColorSwatchPicker(selection: $color)
        SymbolPicker(selection: $symbol, color: Color(hex: color))
    }
}
#endif
