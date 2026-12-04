import SwiftUI

/// Simplified drawings of the Shortcuts screens, so each instruction shows what
/// to look for. They are illustrations, not screenshots, and are hidden from VoiceOver
/// (the instruction text says the same thing).
struct MockShortcutsScreen: View {
    let step: SetupStep

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: 320)
        .background(Color.kiraSurface, in: .rect(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 24, y: 10)
        // A drawing of fixed width: its labels stop growing before they no longer fit.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .openShortcuts:
            MockHeader(title: "Shortcuts")
            HStack(spacing: Theme.Spacing.m) {
                ForEach(0..<2, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: index == 0 ? Palette.indigo : Palette.pink).gradient.opacity(0.75))
                        .frame(height: 64)
                }
            }
            .padding(Theme.Spacing.l)
            Divider()
            HStack {
                MockTab(symbol: "square.stack.fill", title: "Shortcuts", highlighted: false)
                MockTab(symbol: "clock.badge.checkmark.fill", title: "Automation", highlighted: true)
                MockTab(symbol: "sparkles.rectangle.stack.fill", title: "Gallery", highlighted: false)
            }
            .padding(.vertical, Theme.Spacing.m)

        case .newAutomation:
            HStack {
                Text("Automation").font(.title3.weight(.bold))
                Spacer()
                Image(systemName: "plus")
                    .font(.headline)
                    .foregroundStyle(.tint)
                    .padding(8)
                    .modifier(Highlight(shape: .circle))
            }
            .padding(Theme.Spacing.l)
            Divider()
            VStack(spacing: Theme.Spacing.s) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("New Automation")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            .padding(.vertical, Theme.Spacing.xl)

        case .chooseTransaction:
            MockHeader(title: "New Automation")
            MockRow(symbol: "clock.fill", tint: .blue, title: "Time of Day")
            MockRow(symbol: "alarm.fill", tint: .orange, title: "Alarm")
            MockRow(symbol: "creditcard.fill", tint: .green, title: "Transaction", accessory: .chevron, highlighted: true)
            MockRow(symbol: "wifi", tint: .blue, title: "Wi-Fi", isLast: true)

        case .selectCards:
            MockHeader(title: "When I tap")
            MockRow(symbol: "creditcard.fill", tint: .green, title: "Card", value: "Choose", accessory: .chevron, highlighted: true)
            MockRow(symbol: "checkmark.circle.fill", tint: .accentColor, title: "DBS Altitude Visa")
            MockRow(symbol: "checkmark.circle.fill", tint: .accentColor, title: "OCBC 365")
            MockRow(symbol: "square.grid.2x2.fill", tint: .gray, title: "Category", value: "Any", isLast: true)

        case .runImmediately:
            MockHeader(title: "When I tap")
            MockRow(symbol: "circle", tint: .secondary, title: "Run After Confirmation")
            MockRow(symbol: "checkmark.circle.fill", tint: .accentColor, title: "Run Immediately", highlighted: true)
            MockRow(symbol: "bell.slash.fill", tint: .gray, title: "Notify When Run", value: "Off", isLast: true)

        case .addAction:
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                Text("Kira")
                Spacer()
            }
            .font(.subheadline)
            .padding(10)
            .background(Color.kiraFill, in: .rect(cornerRadius: 12, style: .continuous))
            .padding(Theme.Spacing.l)
            Divider()
            MockRow(symbol: "wave.3.right.circle.fill", tint: .accentColor, title: "Log Apple Pay Transaction", subtitle: "Kira", highlighted: true)
            MockRow(symbol: "plus.circle.fill", tint: .accentColor, title: "Add Expense", subtitle: "Kira", isLast: true)

        case .mapFields:
            MockHeader(title: "Log Apple Pay Transaction")
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                mappingRow(field: "Amount")
                mappingRow(field: "Merchant")
                mappingRow(field: "Card")
            }
            .padding(Theme.Spacing.l)

        case .notifications:
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                Image(systemName: "wave.3.right.circle.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Toast Box").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("now").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("$12.50 · Food & Drink · DBS Altitude Visa")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(Theme.Spacing.l)

        case .verify:
            EmptyView()
        }
    }

    private func mappingRow(field: String) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(field)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 76, alignment: .leading)
            HStack(spacing: 4) {
                Image(systemName: "arrow.down.forward.square.fill")
                Text("Shortcut Input")
                Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                Text(field).fontWeight(.semibold)
            }
            .font(.caption)
            .foregroundStyle(.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.tint.opacity(0.14), in: .capsule)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Pieces

private struct MockHeader: View {
    let title: String

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.vertical, Theme.Spacing.m)
                .frame(maxWidth: .infinity)
            Divider()
        }
    }
}

private struct MockRow: View {
    enum Accessory { case none, chevron }

    let symbol: String
    var tint: Color = .accentColor
    let title: String
    var subtitle: String?
    var value: String?
    var accessory: Accessory = .none
    var highlighted = false
    var isLast = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: symbol)
                    .font(.body)
                    .foregroundStyle(tint)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(highlighted ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: Theme.Spacing.s)
                if let value {
                    Text(value).font(.subheadline).foregroundStyle(.secondary)
                }
                if accessory == .chevron {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, 11)
            .modifier(Highlight(shape: .rect(cornerRadius: 12, style: .continuous), isOn: highlighted))
            .padding(.horizontal, Theme.Spacing.xs)
            .padding(.vertical, 2)
            if !isLast { Divider().padding(.leading, 54) }
        }
        .opacity(highlighted ? 1 : 0.55)
    }
}

private struct MockTab: View {
    let symbol: String
    let title: String
    let highlighted: Bool

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.title3)
            Text(title).font(.caption2.weight(.medium))
        }
        .foregroundStyle(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, 6)
        .modifier(Highlight(shape: .rect(cornerRadius: 12, style: .continuous), isOn: highlighted))
        .frame(maxWidth: .infinity)
    }
}

/// Tinted backing with a softly pulsing ring, marking the thing to tap.
private struct Highlight<S: InsettableShape>: ViewModifier {
    let shape: S
    var isOn = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    func body(content: Content) -> some View {
        if isOn {
            content
                .background(.tint.opacity(0.13), in: shape)
                .overlay {
                    shape
                        .strokeBorder(.tint, lineWidth: 2)
                        .opacity(pulsing ? 0.25 : 0.9)
                }
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulsing = true }
                }
        } else {
            content
        }
    }
}

#if DEBUG
#Preview {
    ScrollView {
        VStack(spacing: Theme.Spacing.xl) {
            ForEach(SetupStep.allCases) { step in
                MockShortcutsScreen(step: step)
            }
        }
        .padding()
    }
    .background(Color.kiraBackground)
}
#endif
