import SwiftUI

/// Home's banner: one card at a time, swiped sideways, with a tick tile that
/// shows how many are left. Ticking hides the card for the rest of the day;
/// ticking the last one plays "You're all set." and folds the banner away.
struct InsightBannerStack: View {
    let banners: [InsightBanner]
    var now: Date = .now
    var onAction: (InsightBanner.Action) -> Void

    @AppStorage("insightBanners.dismissed") private var dismissedRaw = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: String?
    /// The last card was ticked: showing "You're all set." before folding away.
    @State private var isFinishing = false
    @State private var checkProgress: CGFloat = 0

    private var dismissed: DismissedBanners { DismissedBanners(raw: dismissedRaw, now: now) }
    private var visible: [InsightBanner] { dismissed.visible(banners) }
    private var current: InsightBanner? {
        visible.first { $0.id == selection } ?? visible.first
    }

    var body: some View {
        if !visible.isEmpty || isFinishing {
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                ZStack {
                    pages
                        .opacity(isFinishing ? 0 : 1)
                    if isFinishing { allSet }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                tickTile
            }
            .padding(.horizontal, 20)
            .padding(.vertical, Theme.Spacing.xl)
            .frame(minHeight: 140)
            .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .sensoryFeedback(.success, trigger: isFinishing) { _, finishing in finishing }
            #if DEBUG
            .onAppear {
                if ProcessInfo.processInfo.arguments.contains("-resetBanners") { dismissedRaw = "" }
            }
            #endif
        }
    }

    // MARK: - Pages

    private var pages: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(visible) { banner in
                        page(banner)
                            .containerRelativeFrame(.horizontal)
                            .id(banner.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $selection)

            if visible.count > 1 { pageDots }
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

    private var pageDots: some View {
        HStack(spacing: 5) {
            ForEach(visible) { banner in
                Circle()
                    .fill(banner.id == current?.id ? Color.primary.opacity(0.6) : Color.primary.opacity(0.18))
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }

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
                        .contentTransition(.numericText())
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
        withAnimation(.easeOut(duration: 0.2)) { isFinishing = true }
        withAnimation(.easeInOut(duration: 0.6).delay(0.15)) { checkProgress = 1 }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(Theme.Motion.spring) {
                dismiss(banner)
                isFinishing = false
            }
            checkProgress = 0
        }
    }

    private func dismiss(_ banner: InsightBanner) {
        var updated = dismissed
        updated.ids.insert(banner.id)
        let index = visible.firstIndex(of: banner)
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            dismissedRaw = updated.raw
            // Stay in place: show the card that slid into the ticked one's slot.
            let remaining = updated.visible(banners)
            if let index, !remaining.isEmpty {
                selection = remaining[min(index, remaining.count - 1)].id
            }
        }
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
