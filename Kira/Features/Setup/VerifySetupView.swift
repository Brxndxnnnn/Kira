import SwiftData
import SwiftUI

/// Final setup step: wait for the first payment delivered by the automation
/// after `startedAt`, then celebrate it.
struct VerifySetupView: View {
    let onBack: () -> Void
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var captures: [Expense]
    @State private var celebrated = false

    init(startedAt: Date, onBack: @escaping () -> Void, onFinish: @escaping () -> Void) {
        self.onBack = onBack
        self.onFinish = onFinish
        // Anything the shortcut logged: an Apple Pay tap or a payment notification.
        let manual = ExpenseSource.manual.rawValue
        let siri = ExpenseSource.siri.rawValue
        _captures = Query(
            filter: #Predicate<Expense> { $0.sourceRaw != manual && $0.sourceRaw != siri && $0.createdAt >= startedAt },
            sort: \Expense.createdAt
        )
    }

    private var captured: Expense? { captures.first }

    var body: some View {
        ZStack {
            if let captured {
                success(captured)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else {
                waiting
                    .transition(.opacity)
            }
            if celebrated, !reduceMotion {
                ConfettiView()
                    .ignoresSafeArea()
            }
        }
        .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), value: captured?.persistentModelID)
        .onChange(of: captured?.persistentModelID, initial: true) { _, id in
            if id != nil { celebrated = true }
        }
        .sensoryFeedback(.success, trigger: celebrated)
    }

    // MARK: Waiting

    private var waiting: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer()
            Image(systemName: "wave.3.right")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
                .frame(width: 148, height: 148)
                .background(.tint.opacity(0.12), in: .circle)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.m) {
                Text(SetupStep.verify.title)
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(SetupStep.verify.detail)
                    .font(.body)
                    .foregroundStyle(.secondary)
                HStack(spacing: Theme.Spacing.s) {
                    ProgressView()
                    Text("Waiting for your first payment…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, Theme.Spacing.s)
            }
            .multilineTextAlignment(.center)

            Spacer()

            VStack(spacing: Theme.Spacing.m) {
                Text("You can leave Kira while you pay. It doesn't need to be open.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("I'll Check Later", action: onFinish)
                    .buttonStyle(KiraProminentButtonStyle())
                Button("Back to the Steps", action: onBack)
                    .font(.subheadline.weight(.medium))
            }
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.bottom, Theme.Spacing.l)
    }

    // MARK: Success

    private func success(_ expense: Expense) -> some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 92))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .green)
                .symbolEffect(.bounce, value: celebrated)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.m) {
                Text("It works")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(expense.needsReview
                    ? "Kira received the payment, but some details were missing. It's waiting in Review for you to fill in. The setup works."
                    : "Your first payment was logged automatically. From now on, just pay.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            KiraCard(padding: Theme.Spacing.l) {
                ExpenseRow(expense: expense)
            }

            Spacer()

            Button("Done", action: onFinish)
                .buttonStyle(KiraProminentButtonStyle())
        }
        .padding(.horizontal, Theme.Spacing.xl)
        .padding(.bottom, Theme.Spacing.l)
    }
}

/// A short burst of falling paper. Purely decorative; omitted under Reduce Motion.
struct ConfettiView: View {
    private struct Piece {
        let angle: Double
        let speed: Double
        let spin: Double
        let size: CGSize
        let color: Color
    }

    private static let duration = 3.2

    @State private var start = Date.now
    @State private var finished = false
    @State private var pieces: [Piece] = (0..<90).map { _ in
        Piece(
            angle: .random(in: (-.pi * 0.92)...(-.pi * 0.08)),
            speed: .random(in: 260...760),
            spin: .random(in: -7...7),
            size: CGSize(width: .random(in: 6...11), height: .random(in: 9...16)),
            color: Color(hex: Palette.all.randomElement()!)
        )
    }

    var body: some View {
        TimelineView(.animation(paused: finished)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSince(start)
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.42)
                for piece in pieces {
                    // Launch upward, slow with drag, then fall under gravity.
                    let drag = 1 - exp(-1.6 * time)
                    let x = origin.x + cos(piece.angle) * piece.speed * drag / 1.6
                    let y = origin.y + sin(piece.angle) * piece.speed * drag / 1.6 + 420 * time * time
                    var layer = context
                    layer.opacity = max(0, min(1, (Self.duration - time) / 0.8))
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.spin * time))
                    layer.fill(
                        Path(roundedRect: CGRect(origin: CGPoint(x: -piece.size.width / 2, y: -piece.size.height / 2), size: piece.size), cornerRadius: 2),
                        with: .color(piece.color)
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            finished = true
        }
    }
}

#if DEBUG
#Preview("Waiting") {
    VerifySetupView(startedAt: .now, onBack: {}, onFinish: {})
        .modelContainer(SampleData.emptyContainer)
}

#Preview("Captured") {
    VerifySetupView(startedAt: .distantPast, onBack: {}, onFinish: {})
        .modelContainer(SampleData.previewContainer)
}
#endif
