import SwiftUI

/// Home's banner: one card at a time, with the edges of the cards still to come
/// peeking out underneath. Swiping sends the front card to the back, to browse;
/// the tick tile shows how many are left, and ticking lifts the front card away
/// for the day as the next one rises into its place. Ticking the last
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
    /// Card ids, front first, once a swipe has sent cards to the back.
    @State private var order: [String] = []
    /// Where a flung card is flying to. Cleared whenever a card comes to the
    /// front, so a card swiped away always returns centred.
    @State private var dragOffsets: [String: CGFloat] = [:]
    /// The live drag. Gesture state resets by itself when the drag ends or is
    /// cancelled (say the page's scroll view takes the touch), so the card
    /// can't be left shifted, nor later swipes ignored.
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.4, dampingFraction: 0.7)))
    private var drag = DragState()
    /// When the card last moved under a sideways drag. The card carries the
    /// tick tile along with the finger, so a swipe that starts on the tile
    /// ends on it too: a tap that lands right after a drag is part of the
    /// swipe, not a tick.
    @State private var lastSwipeMove: Date = .distantPast

    private struct DragState: Equatable {
        var axis: Axis?
        var width: CGFloat = 0
    }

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

    /// Today's banners front first, after any swipes sent cards to the back.
    private var stack: [InsightBanner] {
        let banners = visible
        let known = order.compactMap { id in banners.first { $0.id == id } }
        return known + banners.filter { !order.contains($0.id) }
    }
    private var current: InsightBanner? { stack.first }
    private var peekCount: Int { isFinishing ? 0 : min(max(visible.count - 1, 0), Self.maxPeeks) }

    var body: some View {
        if let front = current {
            ZStack(alignment: .bottom) {
                peeks
                frontCard(front)
                    .id(front.id)
                    .zIndex(1)
                    .transition(reduceMotion ? .opacity : Self.cardSwap)
            }
            .padding(.bottom, CGFloat(peekCount) * Self.peekStep)
            .sensoryFeedback(.success, trigger: isFinishing) { _, finishing in finishing }
            .sensoryFeedback(.impact(weight: .light), trigger: current?.id)
        }
    }

    // MARK: - Card

    /// The front card follows a sideways drag with a slight tilt. Let go far
    /// enough and it flies off and tucks under the stack; otherwise it springs
    /// back. With one card left there's nothing to browse, so it only stretches.
    private func frontCard(_ banner: InsightBanner) -> some View {
        let offset = dragOffsets[banner.id] ?? (drag.axis == .horizontal ? drag.width : 0)
        return HStack(alignment: .top, spacing: Theme.Spacing.m) {
            ZStack {
                page(banner)
                    .opacity(isFinishing ? 0 : 1)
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
        .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(offset == 0 ? 0 : 0.1), radius: 14, y: 6)
        .offset(x: offset)
        .rotationEffect(.degrees(Double(offset / 28)), anchor: .bottom)
        .simultaneousGesture(swipe(banner), isEnabled: !isFinishing)
        .accessibilityAction(named: "Next card") { sendToBack(banner) }
    }

    /// The cards behind the front one, peeking out below, each a little
    /// narrower and fainter. They fill the front card's size.
    private var peeks: some View {
        ZStack(alignment: .bottom) {
            ForEach((0..<peekCount).reversed(), id: \.self) { index in
                let depth = CGFloat(index + 1)
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(Color.kiraSurface.opacity(index == 0 ? 0.7 : 0.45))
                    .padding(.horizontal, 12 * depth)
                    .offset(y: Self.peekStep * depth)
                    .transition(.opacity.combined(with: .offset(y: -Self.peekStep)))
            }
        }
    }

    // MARK: - Swipe

    /// Sideways only: a mostly vertical drag is left to the page's scrolling.
    private func swipe(_ banner: InsightBanner) -> some Gesture {
        let canBrowse = visible.count > 1
        return DragGesture(minimumDistance: 14)
            .updating($drag) { value, state, _ in
                if state.axis == nil {
                    state.axis = abs(value.translation.width) > abs(value.translation.height) ? .horizontal : .vertical
                }
                guard state.axis == .horizontal else { return }
                let width = value.translation.width
                state.width = canBrowse ? width : width * 0.25
            }
            .onChanged { value in
                if abs(value.translation.width) > abs(value.translation.height) {
                    lastSwipeMove = .now
                }
            }
            .onEnded { value in
                let width = value.translation.width
                guard abs(width) > abs(value.translation.height) else { return }
                let flung = abs(width) > 90 || abs(value.predictedEndTranslation.width) > 260
                // Not flung: the gesture state springs back on its own.
                if flung, canBrowse {
                    // Carry on from where the finger let go.
                    dragOffsets[banner.id] = width
                    flyOff(banner, toTheRight: width > 0)
                }
            }
    }

    private func flyOff(_ banner: InsightBanner, toTheRight: Bool) {
        withAnimation(.easeOut(duration: 0.18)) {
            dragOffsets[banner.id] = toTheRight ? 520 : -520
        }
        Task {
            // Bring the next card up while this one is still on its way out.
            try? await Task.sleep(for: .seconds(0.08))
            sendToBack(banner)
        }
    }

    private func sendToBack(_ banner: InsightBanner) {
        guard visible.count > 1 else { return }
        let ids = stack.map(\.id)
        let newOrder = ids.filter { $0 != banner.id } + [banner.id]
        // The card coming to the front may be one swiped away earlier: centre it.
        if let next = newOrder.first { dragOffsets[next] = nil }
        withAnimation(Theme.Motion.resolve(.spring(response: 0.5, dampingFraction: 0.84), reduceMotion: reduceMotion)) {
            order = newOrder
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
            active: CardLift(offset: 16, scale: 0.94, blur: 4, opacity: 0),
            identity: CardLift()
        )
        .animation(.spring(response: 0.45, dampingFraction: 0.84).delay(0.05)),
        removal: .modifier(
            active: CardLift(offset: -26, scale: 0.94, blur: 8, opacity: 0),
            identity: CardLift()
        )
        .animation(.easeIn(duration: 0.22))
    )

    // MARK: - Tick

    private var tickTile: some View {
        Button {
            guard let current, Date.now.timeIntervalSince(lastSwipeMove) > 0.35 else { return }
            tick(current)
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
        // The card coming to the front may be one swiped away earlier: centre it.
        if let next = stack.first(where: { $0.id != banner.id }) { dragOffsets[next.id] = nil }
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
