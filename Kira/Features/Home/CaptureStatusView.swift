import SwiftData
import SwiftUI

/// Reads the newest Apple Pay capture and reports the capture status.
/// Refreshes once a minute so "2m ago" stays truthful while the screen is open.
struct CaptureStatusReader<Content: View>: View {
    @Query(CaptureStatus.latestCaptureDescriptor) private var latest: [Expense]
    @ViewBuilder var content: (CaptureStatus, Date) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            content(CaptureStatus(lastCapture: latest.first?.date), timeline.date)
        }
    }
}

/// Home's capture status: a prompt to set up when nothing has been captured,
/// and a quiet "Last captured …" line once it is working.
struct HomeCaptureStatus: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        CaptureStatusReader { status, now in
            if status.isSetUp {
                HStack(spacing: 6) {
                    Circle().fill(.green).frame(width: 7, height: 7)
                    Text(status.text(now: now))
                        .contentTransition(.numericText())
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Apple Pay capture: \(status.text(now: now))")
            } else {
                Button {
                    router.isShowingSetup = true
                } label: {
                    HStack(spacing: Theme.Spacing.m) {
                        Image(systemName: "wave.3.right.circle.fill")
                            .font(.largeTitle)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Set up Apple Pay capture")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("Not set up yet. Two minutes, once.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(Theme.Spacing.l)
                    .background(.tint.opacity(0.1), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens the setup guide")
            }
        }
    }
}

#if DEBUG
#Preview("Not set up") {
    HomeCaptureStatus().padding()
        .environment(AppRouter())
        .modelContainer(SampleData.emptyContainer)
}

#Preview("Active") {
    HomeCaptureStatus().padding()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
#endif
