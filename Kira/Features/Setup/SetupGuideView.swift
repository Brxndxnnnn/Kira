import SwiftData
import SwiftUI

/// Walkthrough for adding Kira Auto Track (or, before iOS 27, building the Apple Pay
/// automation by hand), ending with a live check that a real payment arrives. The current step is remembered, so
/// leaving for Shortcuts (or the app being closed) resumes where the user left off.
struct SetupGuideView: View {
    /// Called when the guide is closed, finished or not.
    let onClose: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    @AppStorage(AppSettings.Key.setupGuideStep, store: AppSettings.defaults) private var storedStep = 0
    @AppStorage(AppSettings.Key.verifyStartedAt, store: AppSettings.defaults) private var verifyStartedAt = 0.0
    @State private var movingForward = true
    @State private var notificationStatus: NotificationChoice = .undecided
    /// Steps whose pictures have all been seen, which unlocks their Next button.
    @State private var picturesSeen: Set<SetupStep> = []

    private enum NotificationChoice { case undecided, allowed, denied }

    private var steps: [SetupStep] { SetupStep.sequence() }

    private var currentRawValue: Int { storedStep }

    private var step: SetupStep {
        SetupStep(rawValue: currentRawValue).flatMap { steps.contains($0) ? $0 : nil } ?? steps[0]
    }

    private var position: Int { steps.firstIndex(of: step) ?? 0 }
    private var nextStep: SetupStep? { steps.indices.contains(position + 1) ? steps[position + 1] : nil }
    private var previousStep: SetupStep? { position > 0 ? steps[position - 1] : nil }

    /// A step with several pictures keeps Next locked until each has been seen. Not
    /// with VoiceOver, which reads the pictures' captions rather than swiping.
    private var isLocked: Bool {
        step.screenshots.count > 1 && !picturesSeen.contains(step) && !voiceOverEnabled
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ZStack {
                page(for: step)
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if step != .verify { footer }
        }
        .background(Color.kiraBackground)
        .sensoryFeedback(.selection, trigger: currentRawValue)
        .task {
            if await CaptureNotifier.authorizationStatus() == .authorized { notificationStatus = .allowed }
        }
        .onAppear(perform: applyDebugLaunchOptions)
    }

    // MARK: Chrome

    private var header: some View {
        VStack(spacing: Theme.Spacing.m) {
            HStack {
                Text("Step \(position + 1) of \(steps.count)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(9)
                        .background(Color.kiraFill, in: .circle)
                }
                .accessibilityLabel("Close setup guide")
            }
            ProportionBar(
                fraction: Double(position + 1) / Double(steps.count),
                color: .accentColor,
                height: 5
            )
            .kiraAnimation(value: currentRawValue)
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.top, Theme.Spacing.l)
        .padding(.bottom, Theme.Spacing.s)
    }

    private var footer: some View {
        VStack(spacing: Theme.Spacing.s) {
            if isLocked {
                Text("See all \(step.screenshots.count) pictures to continue")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            footerButtons
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.vertical, Theme.Spacing.l)
        .kiraAnimation(value: currentRawValue)
        .kiraAnimation(value: isLocked)
    }

    private var footerButtons: some View {
        HStack(spacing: Theme.Spacing.m) {
            if previousStep != nil {
                Button {
                    go(to: previousStep)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline)
                        .frame(width: 50, height: 50)
                        .background(Color.kiraFill, in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Previous step")
                .transition(.scale.combined(with: .opacity))
            }
            Button(nextButtonTitle) {
                if let nextStep { go(to: nextStep) } else { onClose() }
            }
            .buttonStyle(KiraProminentButtonStyle())
            .disabled(isLocked)
        }
    }

    private var nextButtonTitle: String {
        if nextStep == nil { return "Done" }
        return step == .notifications && notificationStatus == .undecided ? "Not Now" : "Next"
    }

    // MARK: Pages

    @ViewBuilder
    private func page(for step: SetupStep) -> some View {
        if step == .verify {
            VerifySetupView(
                startedAt: Date(timeIntervalSince1970: verifyStartedAt),
                onBack: { go(to: previousStep) },
                onFinish: finish
            )
        } else {
            ScrollView {
                VStack(spacing: Theme.Spacing.xl) {
                    Group {
                        if step == .notifications {
                            NotificationPreview()
                        } else {
                            SetupScreenshots(shots: step.screenshots) { picturesSeen.insert(step) }
                        }
                    }
                    .padding(.top, Theme.Spacing.l)

                    VStack(spacing: Theme.Spacing.m) {
                        if step.isCritical {
                            Label("Don't skip this one", systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.orange.opacity(0.14), in: .capsule)
                        }
                        Text(step.title)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        Text(step.detail)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    if step == .addShortcut {
                        Button {
                            openURL(SetupStep.autoTrackURL)
                        } label: {
                            Label("Add Kira Auto Track", systemImage: "plus.circle.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, Theme.Spacing.xl)
                                .padding(.vertical, 14)
                                .background(.tint, in: .capsule)
                        }
                        .buttonStyle(PressableStyle())
                    } else if step.happensInShortcuts {
                        Button {
                            openURL(SetupStep.shortcutsURL)
                        } label: {
                            Label("Open Shortcuts", systemImage: "arrow.up.forward.app.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.tint)
                                .padding(.horizontal, Theme.Spacing.l)
                                .padding(.vertical, 11)
                                .background(.tint.opacity(0.14), in: .capsule)
                        }
                        .buttonStyle(PressableStyle())
                    } else if step == .notifications {
                        notificationControl
                    }
                }
                .padding(.horizontal, Theme.Spacing.xl)
                .padding(.bottom, Theme.Spacing.xl)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder
    private var notificationControl: some View {
        switch notificationStatus {
        case .undecided:
            Button("Allow Notifications", systemImage: "bell.badge.fill") {
                Task {
                    let granted = await CaptureNotifier.requestAuthorization()
                    AppSettings.confirmationNotificationsEnabled = granted
                    withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                        notificationStatus = granted ? .allowed : .denied
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, 11)
            .background(.tint.opacity(0.14), in: .capsule)
            .buttonStyle(PressableStyle())
        case .allowed:
            Label("Confirmations are on", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
        case .denied:
            Text("Notifications are off for Kira. Payments are still logged; you can allow notifications later in the Settings app.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Navigation

    private func go(to target: SetupStep?) {
        guard let target else { return }
        movingForward = (steps.firstIndex(of: target) ?? 0) > position
        // Start listening from the moment the verify step is first reached, and keep
        // that moment across relaunches so a payment made meanwhile still counts.
        if target == .verify, verifyStartedAt == 0 {
            verifyStartedAt = Date.now.timeIntervalSince1970
        }
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            storedStep = target.rawValue
        }
    }

    private func finish() {
        storedStep = 0
        verifyStartedAt = 0
        onClose()
    }

    /// `-setupStep N` jumps to a step at launch. Debug only.
    private func applyDebugLaunchOptions() {
        #if DEBUG
        if let value = UserDefaults.standard.object(forKey: "setupStep") as? Int ?? Int(UserDefaults.standard.string(forKey: "setupStep") ?? ""),
           let target = SetupStep(rawValue: value) {
            if target == .verify { verifyStartedAt = Date.now.timeIntervalSince1970 }
            storedStep = target.rawValue
        }
        #endif
    }
}

#if DEBUG
#Preview {
    SetupGuideView {}
        .modelContainer(SampleData.emptyContainer)
}
#endif
