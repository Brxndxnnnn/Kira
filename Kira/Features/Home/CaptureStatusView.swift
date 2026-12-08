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
