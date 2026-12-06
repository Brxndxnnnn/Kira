import SwiftUI

/// First-launch welcome: three short pages on what Kira does, then straight
/// into the setup guide. Skippable at every point.
struct OnboardingView: View {
    /// Called when the user leaves onboarding, having finished setup or skipped it.
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    /// If the app was closed part-way through the guide, resume it rather than starting over.
    @State private var showingGuide = AppSettings.defaults.integer(forKey: AppSettings.Key.setupGuideStep) > 0

    private struct Page {
        let symbol: String
        let title: String
        let message: String
    }

    private let pages = [
        Page(symbol: "wave.3.right", title: "Just pay",
             message: SetupStep.canAddFromLink
                ? "Kira logs Apple Pay payments and PayNow and PayLah! transfers the moment you make them. No typing, no receipts."
                : "Kira logs every Apple Pay payment the moment you make it. No typing, no receipts."),
        Page(symbol: "chart.pie.fill", title: "See where it goes",
             message: "This month's spending by category and by card, at a glance, in Singapore dollars."),
        Page(symbol: "lock.shield.fill", title: "Yours alone",
             message: "Everything stays on this iPhone. No account, no bank login, nothing sent anywhere."),
    ]

    var body: some View {
        ZStack {
            if showingGuide {
                SetupGuideView(onClose: onFinish)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else {
                welcome
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            }
        }
        .background(Color.kiraBackground)
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip", action: onFinish)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.top, Theme.Spacing.l)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    pageView(pages[index], isCurrent: page == index)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 7) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.kiraFill))
                        .frame(width: index == page ? 22 : 7, height: 7)
                }
            }
            .kiraAnimation(value: page)
            .padding(.bottom, Theme.Spacing.xl)
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of \(pages.count)")

            VStack(spacing: Theme.Spacing.m) {
                Button(page == pages.count - 1 ? "Set Up Automatic Logging" : "Continue") {
                    withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                        if page == pages.count - 1 { showingGuide = true } else { page += 1 }
                    }
                }
                .buttonStyle(KiraProminentButtonStyle())
                .contentTransition(.interpolate)

                Text(SetupStep.canAddFromLink
                    ? "About a minute: add one shortcut and turn on two switches."
                    : "Setup takes a few minutes in the Shortcuts app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .opacity(page == pages.count - 1 ? 1 : 0)
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.l)
        }
        .sensoryFeedback(.selection, trigger: page)
    }

    private func pageView(_ content: Page, isCurrent: Bool) -> some View {
        VStack(spacing: Theme.Spacing.xl) {
            Image(systemName: content.symbol)
                .font(.system(size: 76, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, options: .nonRepeating, value: isCurrent)
                .frame(width: 176, height: 176)
                .background(.tint.opacity(0.12), in: .circle)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.m) {
                Text(content.title)
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(content.message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if DEBUG
#Preview {
    OnboardingView {}
        .modelContainer(SampleData.emptyContainer)
}
#endif
