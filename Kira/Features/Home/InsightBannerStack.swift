import SwiftUI

/// Home's banner: one card at a time, with the edges of the cards still to come
/// peeking out underneath. The tick tile shows how many are left; ticking lifts
/// the front card away and the next one rises into its place. Ticking the last
/// one plays "You're all set." and folds the banner away. A ticked card stays
/// hidden for the rest of the day.
struct InsightBannerStack: View {
    let banners: [InsightBanner]
    var now: Date = .now
    var onAction: (InsightBanner.Action) -> Void

    @AppStorage(InsightBannerStack.dismissedKey) private var dismissedRaw = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last card was ticked: showing "You're all set." before folding away.
    @State private var isFinishing = false
    @State private var checkProgress: CGFloat = 0

    /// How many card edges peek out below the front card, at most.
    private static let maxPeeks = 2
    private static let peekStep: CGFloat = 7

    static let dismissedKey = "insightBanners.dismissed"

    #if DEBUG
    /// `-resetBanners` brings back today's ticked banners, once per launch.
    private static let resetOnLaunch: Void = {
        if ProcessInfo.processInfo.arguments.contains("-resetBanners") {
            UserDefaults.standard.removeObject(forKey: dismissedKey)
        }
    }()
    #endif

    init(banners: [InsightBanner], now: Date = .now, onAction: @escaping (InsightBanner.Action) -> Void) {
        #if DEBUG
        _ = Self.resetOnLaunch
        #endif
        self.banners = banners
        self.now = now
        self.onAction = onAction
    }

    private var dismissed: DismissedBanners { DismissedBanners(raw: dismissedRaw, now: now) }
    private var visible: [InsightBanner] { dismissed.visible(banners) }
    private var current: InsightBanner? { visible.first }
    private var peekCount: Int { isFinishing ? 0 : min(max(visible.count - 1, 0), Self.maxPeeks) }

    var body: some View {
        if !visible.isEmpty || isFinishing {
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                ZStack {
                    if let current, !isFinishing {
                        page(current)
                            .id(current.id)
                            .transition(reduceMotion ? .opacity : Self.cardSwap)
                    }
                    if isFinishing {
                        allSet.transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                tickTile
            }
            .padding(.horizontal, 20)
            .padding(.vertical, Theme.Spacing.xl)
            .frame(minHeight: 140)
            .background(alignment: .bottom) { cardStack }
            .padding(.bottom, CGFloat(peekCount) * Self.peekStep)
            .sensoryFeedback(.success, trigger: isFinishing) { _, finishing in finishing }
            .sensoryFeedback(.impact(weight: .light), trigger: visible.count)
        }
    }

    // MARK: - Card

    /// The front card's surface, with the cards behind it peeking out below,
    /// each a little narrower and fainter.
    private var cardStack: some View {
        ZStack(alignment: .bottom) {
            ForEach((0..<peekCount).reversed(), id: \.self) { index in
                let depth = CGFloat(index + 1)
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(Color.kiraSurface.opacity(index == 0 ? 0.7 : 0.45))
                    .padding(.horizontal, 12 * depth)
                    .offset(y: Self.peekStep * depth)
                    .transition(.opacity.combined(with: .offset(y: -Self.peekStep)))
            }
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Color.kiraSurface)
        }
    }

    @ViewBuilder
    private func page(_ banner: InsightBanner) -> some View {
        if banner.action == .none {
            pageContent(banner)
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Done for today") { tick(banner) }
        } else {
            Button {
                onAction(banner.action)
            } label: {
                pageContent(banner)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: "Done for today") { tick(banner) }
        }
    }

    private func pageContent(_ banner: InsightBanner) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: 6) {
                Image(systemName: banner.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(banner.tone.color)
                Text(banner.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if banner.action != .none {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            Text(banner.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    /// The front card lifts up and away, softening as it goes; the next one
    /// rises from the card behind it.
    private static let cardSwap = AnyTransition.asymmetric(
        insertion: .modifier(
            active: CardLift(offset: 22, scale: 0.97, blur: 6, opacity: 0),
            identity: CardLift()
        )
        .animation(.spring(response: 0.5, dampingFraction: 0.84).delay(0.12)),
        removal: .modifier(
            active: CardLift(offset: -26, scale: 0.94, blur: 8, opacity: 0),
            identity: CardLift()
        )
        .animation(.easeIn(duration: 0.22))
    )

    // MARK: - Tick

    private var tickTile: some View {
        Button {
            if let current { tick(current) }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "checkmark")
                    .font(.title3.weight(.bold))
                if !isFinishing {
                    Text("\(visible.count)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }
            }
            .foregroundStyle(isFinishing ? Color.white : Color.secondary)
            .frame(width: 46, height: isFinishing ? 46 : 62)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isFinishing ? AnyShapeStyle(Self.doneGradient) : AnyShapeStyle(Color.kiraFill))
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(isFinishing || current == nil)
        .accessibilityLabel("Done for today")
        .accessibilityValue(visible.count == 1 ? "1 card" : "\(visible.count) cards")
    }

    private static let doneGradient = LinearGradient(
        colors: [Color(hex: Palette.purple), Color(hex: Palette.blue)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    private var allSet: some View {
        VStack(spacing: Theme.Spacing.s) {
            ZStack {
                Circle()
                    .trim(from: 0, to: checkProgress)
                    .stroke(.secondary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(checkProgress >= 1 ? 1 : 0)
                    .scaleEffect(checkProgress >= 1 ? 1 : 0.6)
            }
            .frame(width: 38, height: 38)
            Text("You're all set.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You're all set.")
    }

    /// Hides `banner` for today. The last one plays the finish first, so the
    /// banner doesn't just vanish under the user's thumb.
    private func tick(_ banner: InsightBanner) {
        let isLast = visible.count == 1
        guard isLast, !reduceMotion else {
            dismiss(banner)
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { isFinishing = true }
        withAnimation(.easeInOut(duration: 0.6).delay(0.2)) { checkProgress = 1 }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(Theme.Motion.spring) {
                dismiss(banner, animated: false)
                isFinishing = false
            }
            checkProgress = 0
        }
    }

    private func dismiss(_ banner: InsightBanner, animated: Bool = true) {
        var updated = dismissed
        updated.ids.insert(banner.id)
        let animation: Animation? = animated
            ? Theme.Motion.resolve(.spring(response: 0.5, dampingFraction: 0.86), reduceMotion: reduceMotion)
            : nil
        if let animation {
            withAnimation(animation) { dismissedRaw = updated.raw }
        } else {
            dismissedRaw = updated.raw
        }
    }
}

/// Offset, scale, blur and fade together, for the card swap.
private struct CardLift: ViewModifier {
    var offset: CGFloat = 0
    var scale: CGFloat = 1
    var blur: CGFloat = 0
    var opacity: Double = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: .top)
            .offset(y: offset)
            .blur(radius: blur)
            .opacity(opacity)
    }
}

private extension InsightBanner.Tone {
    var color: Color {
        switch self {
        case .info: .accentColor
        case .good: .green
        case .warning: .orange
        }
    }
}
