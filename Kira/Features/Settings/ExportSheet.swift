import SwiftUI

/// Shown once a CSV export or a backup has been written: says what is in it and hands it to the share sheet.
struct ExportSheet: View {
    let export: CSVExporter.Export

    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            Image(systemName: export.kind == .backup ? "externaldrive.fill.badge.checkmark" : "tablecells.fill")
                .font(.system(size: 40, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
                .frame(width: 88, height: 88)
                .background(.tint.opacity(0.12), in: .circle)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.s) {
                Text(export.kind == .backup ? "Your backup is ready" : "Your export is ready")
                    .font(.title2.weight(.semibold))
                Text(summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            Spacer(minLength: 0)

            VStack(spacing: Theme.Spacing.m) {
                ShareLink(item: export.url) {
                    Label("Share or Save", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KiraProminentButtonStyle())

                Button("Done") { dismiss() }
                    .font(.subheadline.weight(.medium))
            }
        }
        .padding(Theme.Spacing.xl)
        .padding(.top, Theme.Spacing.l)
        .frame(maxWidth: .infinity)
        .background(Color.kiraBackground)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { appeared = true }
    }

    private var summary: String {
        if export.kind == .backup {
            let count = export.expenseCount == 1 ? "1 payment" : "\(export.expenseCount) payments"
            return "\(count), with your categories, cards, merchant rules and split bills. Save it to Files or iCloud Drive, then use Restore from Backup on your new iPhone or after reinstalling. Anyone with the file can read it."
        }
        let count = export.expenseCount == 1 ? "1 expense" : "\(export.expenseCount) expenses"
        return "\(count) in a CSV file that opens in Numbers, Excel or Google Sheets. Once you share it, the copy is no longer under Kira's control."
    }
}

#if DEBUG
#Preview {
    Color.kiraBackground
        .sheet(isPresented: .constant(true)) {
            ExportSheet(export: .init(url: URL.temporaryDirectory.appending(path: "Kira Expenses.csv"), expenseCount: 214))
        }
}
#endif
