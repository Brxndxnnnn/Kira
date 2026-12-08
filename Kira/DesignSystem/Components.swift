import SwiftUI

// MARK: - Card container

/// The standard surface for grouped content.
struct KiraCard<Content: View>: View {
    var padding: CGFloat = Theme.Spacing.l
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

/// Small uppercase-free section title with an optional trailing action.
struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title: title) { EmptyView() }
    }
}

// MARK: - Category icon

/// Tinted rounded-square glyph used wherever a category is shown.
struct CategoryIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40

    init(category: Category?, size: CGFloat = 40) {
        self.symbol = category.displaySymbol
        self.color = category.displayColor
        self.size = size
    }

    init(symbol: String, color: Color, size: CGFloat = 40) {
        self.symbol = symbol
        self.color = color
        self.size = size
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(color.gradient.opacity(0.18))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Expense row

struct ExpenseRow: View {
    let expense: Expense
    /// Day-grouped lists show the time; mixed lists show the date.
    var showsDate = false
    /// Home's short form: "6:58 PM" today, "Yesterday", or the date, and no
    /// card, so the line fits without cutting off.
    var isCompact = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // At the largest text sizes there is no room for two columns:
                // everything stacks, and nothing is truncated.
                HStack(alignment: .top, spacing: Theme.Spacing.m) {
                    icon
                    VStack(alignment: .leading, spacing: 2) {
                        Text(expense.displayMerchant)
                            .font(.body.weight(.medium))
                        amountText
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        reviewBadge
                    }
                    Spacer(minLength: 0)
                }
            } else {
                HStack(spacing: Theme.Spacing.m) {
                    icon

                    VStack(alignment: .leading, spacing: 2) {
                        Text(expense.displayMerchant)
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: Theme.Spacing.s)

                    VStack(alignment: .trailing, spacing: 2) {
                        amountText
                            .lineLimit(1)
                            .fixedSize()
                        reviewBadge
                    }
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var amountUnknown: Bool { expense.needsReview && expense.amount == 0 }

    private var icon: some View { ExpenseIcon(expense: expense) }

    /// An unread amount is shown as a dash rather than a misleading "$0.00".
    /// Money received reads "+$15.00" in green.
    @ViewBuilder
    private var amountText: some View {
        if amountUnknown {
            // Says what to do, rather than a dash and "Review".
            HStack(spacing: 4) {
                Image(systemName: "plus.circle.fill")
                Text("Add amount")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tint)
        } else {
            Text(amountUnknown ? "—" : expense.signedFormattedAmount)
                .font(.amount(.body))
                .monospacedDigit()
                .foregroundStyle(amountUnknown ? Color.secondary : expense.isReceived ? Color.green : Color.primary)
        }
    }

    /// "Food & Drink" for spending, "Received · PayNow" for money in, the service
    /// for a transfer that has no category yet.
    private var kindLabel: String {
        if expense.isReceived { return "Received · \(expense.source.label)" }
        if expense.category == nil, expense.source.isTransfer { return expense.source.label }
        return expense.category.displayName
    }

    @ViewBuilder
    private var reviewBadge: some View {
        if expense.isSplit, expense.owedToYou > 0 {
            // A split bill friends haven't all paid back yet.
            Label("\(Money.format(expense.owedToYou, currency: expense.currencyCode)) owed", systemImage: "person.2.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tint)
                .labelStyle(.titleAndIcon)
        } else if expense.needsReview && !amountUnknown {
            HStack(spacing: 3) {
                Image(systemName: "exclamationmark.circle.fill")
                Text("Review")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.orange)
            .lineLimit(1)
            .fixedSize()
        }
    }

    /// Card name goes last so it is the part that truncates on narrow screens.
    private var subtitle: String {
        var parts = [kindLabel]
        if isCompact {
            let calendar = Calendar.current
            parts.append(
                calendar.isDateInToday(expense.date) ? expense.date.formatted(date: .omitted, time: .shortened)
                    : calendar.isDateInYesterday(expense.date) ? "Yesterday"
                    : expense.date.formatted(.dateTime.day().month(.abbreviated))
            )
            return parts.joined(separator: " · ")
        }
        parts.append(showsDate
            ? expense.date.formatted(.dateTime.day().month(.abbreviated))
            : expense.date.formatted(date: .omitted, time: .shortened))
        // "PayLah! · 6:58 PM · PayLah!" says it twice.
        if let card = expense.card, card.displayName != parts[0] { parts.append(card.displayName) }
        return parts.joined(separator: " · ")
    }

    private var accessibilityText: String {
        var text = if expense.isReceived {
            "Received \(expense.formattedAmount) from \(expense.displayMerchant) by \(expense.source.label)"
        } else if amountUnknown {
            "\(expense.displayMerchant), amount to add"
        } else {
            "\(expense.displayMerchant), \(amountUnknown ? "amount unknown" : expense.formattedAmount), \(expense.category.displayName)"
        }
        if let card = expense.card { text += ", \(card.displayName)" }
        text += ", \(expense.date.formatted(date: .abbreviated, time: .shortened))"
        if expense.needsReview { text += ", needs review" }
        if expense.isSplit, expense.owedToYou > 0 {
            text += ", split, \(Money.format(expense.owedToYou, currency: expense.currencyCode)) owed to you"
        }
        return text
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            Image(systemName: symbol)
                .font(.system(size: 52, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
                .frame(width: 112, height: 112)
                .background(.tint.opacity(0.12), in: .circle)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.s) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(KiraProminentButtonStyle(fullWidth: false))
                    .padding(.top, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: 420)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : 12)
        .onAppear {
            withAnimation(Theme.Motion.resolve(Theme.Motion.gentle, reduceMotion: reduceMotion)) { appeared = true }
        }
    }
}

// MARK: - Buttons

/// Accent-filled capsule for the primary action on a screen.
struct KiraProminentButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            // The accent is deep in light mode and pale in dark mode; the page
            // background colour (white / black) contrasts with it in both.
            .foregroundStyle(isEnabled ? Color(.systemBackground) : .white)
            .padding(.vertical, 14)
            .padding(.horizontal, Theme.Spacing.xl)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.systemGray3)), in: .capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
    }
}

/// Pressable style that gently scales its label; for tappable cards and chips.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Theme.Motion.snappy, value: configuration.isPressed)
    }
}

// MARK: - Chips and bars

/// Capsule tag used for filters and category choices.
struct Chip: View {
    let title: String
    var symbol: String?
    var color: Color = .accentColor
    var isSelected = false

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : color)
            }
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isSelected ? AnyShapeStyle(color) : AnyShapeStyle(Color.kiraFill), in: .capsule)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Thin proportional bar. `fraction` is 0...1.
struct ProportionBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Color.kiraFill)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(color.gradient)
                        .frame(width: max(height, proxy.size.width * min(max(fraction, 0), 1)))
                }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Animated amount

/// Counts smoothly between amounts. The interpolation runs on `Double` (it is
/// only pixels on screen); the resting frame always renders the exact `Decimal`.
struct CountUpAmount: View, Animatable {
    /// The value being animated; set equal to `exact.doubleValue` inside `withAnimation`.
    var animated: Double
    let exact: Decimal
    var currency: String = Money.homeCurrency

    var animatableData: Double {
        get { animated }
        set { animated = newValue }
    }

    var body: some View {
        Text(Money.format(displayed, currency: currency))
            .monospacedDigit()
            .accessibilityLabel(Money.format(exact, currency: currency))
    }

    private var displayed: Decimal {
        let target = exact.doubleValue
        if abs(animated - target) < 0.005 { return exact }
        return Decimal(animated).rounded(scale: 2)
    }
}

#if DEBUG
#Preview("Components") {
    ScrollView {
        VStack(spacing: Theme.Spacing.l) {
            KiraCard {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    SectionHeader("Card")
                    ExpenseRow(expense: SampleData.anyExpense)
                    ProportionBar(fraction: 0.6, color: Color(hex: Palette.orange))
                    HStack {
                        Chip(title: "Food & Drink", symbol: "fork.knife", color: Color(hex: Palette.orange), isSelected: true)
                        Chip(title: "Transport", symbol: "tram.fill", color: Color(hex: Palette.blue))
                    }
                    Button("Primary action") {}.buttonStyle(KiraProminentButtonStyle())
                }
            }
            EmptyStateView(symbol: "tray", title: "Nothing here", message: "A designed empty state.", actionTitle: "Do something") {}
        }
        .padding()
    }
    .background(Color.kiraBackground)
    .modelContainer(SampleData.previewContainer)
}
#endif
