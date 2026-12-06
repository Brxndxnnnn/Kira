import AVKit
import SwiftUI

/// Plays the setup walkthrough video on the guide's `video` step. Playback is
/// left to the user (no autoplay) and stops when the page is left. Shows a
/// placeholder when no video is bundled.
struct SetupVideoView: View {
    let url: URL?

    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
                    .accessibilityLabel("Setup walkthrough video")
            } else {
                VStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                    Text("Video coming soon")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.kiraFill)
                .accessibilityElement(children: .combine)
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .frame(maxWidth: 260)
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 24, y: 10)
        .onAppear {
            if player == nil, let url { player = AVPlayer(url: url) }
        }
        .onDisappear { player?.pause() }
    }
}

#if DEBUG
#Preview {
    SetupVideoView(url: nil)
        .padding()
        .background(Color.kiraBackground)
}
#endif
