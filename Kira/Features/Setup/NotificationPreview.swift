import SwiftUI

/// A drawing of Kira's "payment logged" notification for the setup guide's notifications step.
/// Hidden from VoiceOver: the step's text describes it.
struct NotificationPreview: View {
    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            // The app icon, as iOS shows on every notification from Kira.
            Image("KiraAppIcon")
                .resizable()
                .frame(width: 38, height: 38)
                .clipShape(.rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Toast Box").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("now").font(.caption).foregroundStyle(.secondary)
                }
                Text("$12.50 · Food & Drink · DBS Altitude Visa")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: 320)
        .background(Color.kiraSurface, in: .rect(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 24, y: 10)
        // A drawing of fixed width: its labels stop growing before they no longer fit.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    NotificationPreview()
        .padding()
        .background(Color.kiraBackground)
}
#endif
