import SwiftUI

/// The screenshots for one setup step. A single screenshot is shown as is; several
/// become a swipeable strip, each with its caption. The next picture peeks in at the
/// edge, the strip nudges once when it appears, and a hint under it says how many
/// are left, so it's clear there is more to see.
struct SetupScreenshots: View {
    let shots: [SetupScreenshot]
    /// Called once every picture has been on screen.
    var onSeenAll: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentIndex: Int? = 0
    @State private var seen: Set<Int> = [0]
    @State private var nudge: CGFloat = 0

    private var current: Int { currentIndex ?? 0 }
    private var seenAll: Bool { seen.count >= shots.count }

    var body: some View {
        if shots.count == 1, let shot = shots.first {
            SetupScreenshotView(shot: shot)
        } else {
            VStack(spacing: Theme.Spacing.m) {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Theme.Spacing.s) {
                        ForEach(Array(shots.enumerated()), id: \.offset) { index, shot in
                            VStack(spacing: Theme.Spacing.m) {
                                SetupScreenshotView(shot: shot)
                                if let caption = shot.caption {
                                    Text("\(index + 1). \(caption)")
                                        .font(.subheadline.weight(.medium))
                                        .multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                        }
                    }
                    .scrollTargetLayout()
                    .offset(x: nudge)
                }
                // Narrower than the page, so the next picture shows at the edge.
                .contentMargins(.horizontal, 40, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $currentIndex)
                // Lets each card's shadow and its neighbours show past the strip's edges.
                .scrollClipDisabled()
                .padding(.horizontal, -Theme.Spacing.xl)

                pager
            }
            .onChange(of: currentIndex) { _, index in
                seen.insert(index ?? 0)
                if seenAll { onSeenAll() }
            }
            .task { await nudgeOnce() }
        }
    }

    /// Arrows either side of the dots, and a line saying what's left to see.
    private var pager: some View {
        VStack(spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.l) {
                arrow("chevron.left", label: "Previous picture", to: current - 1)
                PageDots(count: shots.count, current: current, seen: seen) { show($0) }
                arrow("chevron.right", label: "Next picture", to: current + 1)
            }
            Group {
                if seenAll {
                    Label("You've seen all \(shots.count)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("Swipe to see all \(shots.count) pictures", systemImage: "hand.draw.fill")
                        .foregroundStyle(.tint)
                }
            }
            .font(.footnote.weight(.semibold))
            .contentTransition(.opacity)
        }
        .kiraAnimation(Theme.Motion.snappy, value: seenAll)
    }

    private func arrow(_ symbol: String, label: String, to index: Int) -> some View {
        Button {
            show(index)
        } label: {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .frame(width: 34, height: 34)
                .background(Color.kiraFill, in: .circle)
        }
        .buttonStyle(PressableStyle())
        .disabled(!shots.indices.contains(index))
        .opacity(shots.indices.contains(index) ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private func show(_ index: Int) {
        guard shots.indices.contains(index) else { return }
        withAnimation(Theme.Motion.resolve(Theme.Motion.snappy, reduceMotion: reduceMotion)) { currentIndex = index }
    }

    /// A small slide towards the next picture and back, as a hint that the strip moves.
    private func nudgeOnce() async {
        guard !reduceMotion else { return }
        try? await Task.sleep(for: .seconds(0.8))
        guard current == 0, !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.3)) { nudge = -48 }
        try? await Task.sleep(for: .seconds(0.3))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { nudge = 0 }
    }
}

/// One cropped screenshot of the Shortcuts app with the control to tap outlined.
/// Hidden from VoiceOver: the step's text says the same thing.
struct SetupScreenshotView: View {
    let shot: SetupScreenshot

    /// Taller crops are drawn narrower, so a step's text stays in reach without scrolling far.
    private static let maxHeight: CGFloat = 400

    var body: some View {
        let visibleAspect = shot.crop.width / (shot.crop.height * SetupScreenshot.aspectRatio)
        Color.clear
            .aspectRatio(visibleAspect, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let fullWidth = geometry.size.width / shot.crop.width
                    let fullHeight = fullWidth * SetupScreenshot.aspectRatio
                    ZStack(alignment: .topLeading) {
                        Image(shot.asset)
                            .resizable()
                            .frame(width: fullWidth, height: fullHeight)
                        TapHighlight()
                            .frame(
                                width: shot.highlight.width * fullWidth + 8,
                                height: shot.highlight.height * fullHeight + 8
                            )
                            .offset(x: shot.highlight.minX * fullWidth - 4, y: shot.highlight.minY * fullHeight - 4)
                    }
                    .offset(x: -shot.crop.minX * fullWidth, y: -shot.crop.minY * fullHeight)
                }
            }
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.1), radius: 20, y: 8)
            // Limit the width, not the height: a height limit would stretch this view to
            // whatever height it is offered (such as the tallest picture in a strip).
            .frame(maxWidth: Self.maxHeight * visibleAspect)
            .accessibilityHidden(true)
    }
}

/// A softly pulsing outline marking the thing to tap.
private struct TapHighlight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.kiraAccent, lineWidth: 3)
            .background(Color.kiraAccent.opacity(0.12), in: .rect(cornerRadius: 12, style: .continuous))
            .opacity(pulsing ? 0.45 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulsing = true }
            }
    }
}

/// Dots under a strip of screenshots; tapping one jumps to it. Pictures not yet
/// seen are paler, so it's plain how many are left.
private struct PageDots: View {
    let count: Int
    let current: Int
    let seen: Set<Int>
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Button {
                    select(index)
                } label: {
                    Capsule()
                        .fill(fill(index))
                        .frame(width: index == current ? 18 : 7, height: 7)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Picture \(index + 1) of \(count)")
                .accessibilityAddTraits(index == current ? .isSelected : [])
            }
        }
        .kiraAnimation(Theme.Motion.snappy, value: current)
    }

    private func fill(_ index: Int) -> Color {
        if index == current { return .accentColor }
        return seen.contains(index) ? Color.accentColor.opacity(0.4) : Color.secondary.opacity(0.25)
    }
}

#if DEBUG
#Preview("All steps") {
    ScrollView {
        VStack(spacing: Theme.Spacing.xl) {
            ForEach(SetupStep.allCases) { step in
                if !step.screenshots.isEmpty {
                    Text(step.title).font(.headline)
                    SetupScreenshots(shots: step.screenshots)
                }
            }
        }
        .padding()
    }
    .background(Color.kiraBackground)
}
#endif
