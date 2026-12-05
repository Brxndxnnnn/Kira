import SwiftUI

/// The screenshots for one setup step. A single screenshot is shown as is; several
/// become a swipeable strip, each with its caption and position ("2 of 5").
struct SetupScreenshots: View {
    let shots: [SetupScreenshot]

    @State private var currentIndex: Int? = 0

    var body: some View {
        if shots.count == 1, let shot = shots.first {
            SetupScreenshotView(shot: shot)
        } else {
            VStack(spacing: Theme.Spacing.m) {
                ScrollView(.horizontal, showsIndicators: false) {
                    // Wider than the page margin plus shadow, so neighbours stay off screen.
                    LazyHStack(alignment: .top, spacing: Theme.Spacing.xl * 2) {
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
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $currentIndex)
                // Lets each card's shadow show instead of being cut at the strip's edges.
                .scrollClipDisabled()

                PageDots(count: shots.count, current: currentIndex ?? 0) { index in
                    withAnimation(Theme.Motion.snappy) { currentIndex = index }
                }
            }
        }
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

/// Dots under a strip of screenshots; tapping one jumps to it.
private struct PageDots: View {
    let count: Int
    let current: Int
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Button {
                    select(index)
                } label: {
                    Capsule()
                        .fill(index == current ? Color.accentColor : Color.secondary.opacity(0.35))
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
