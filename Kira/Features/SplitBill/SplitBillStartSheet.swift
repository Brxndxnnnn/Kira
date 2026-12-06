import PhotosUI
import SwiftData
import SwiftUI
import VisionKit

/// First step of splitting a payment: scan a receipt, pick a photo of one, or
/// type the items in. Any failure keeps the user here with the reason and the
/// manual option, never a half-read bill presented as finished.
struct SplitBillStartSheet: View {
    let expense: Expense
    var scanner = ReceiptScanner()
    var onCreated: (SplitBill) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var isShowingCamera = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isReading = false
    @State private var problem: String?
    @State private var draft: ScanDraft?

    /// A read receipt waiting to be checked. Lives only in memory.
    private struct ScanDraft: Identifiable, Hashable {
        let id = UUID()
        let extraction: RawExtraction
        let image: Data

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    private var cameraAvailable: Bool { VNDocumentCameraViewController.isSupported }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Spacing.xl) {
                    VStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "receipt")
                            .font(.system(size: 44, weight: .medium))
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                        Text("Split this bill")
                            .font(.title2.weight(.semibold))
                        Text("Kira reads the items from the receipt on your iPhone. The photo isn't saved or sent anywhere.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, Theme.Spacing.l)

                    if isReading {
                        ProgressView("Reading the receipt…")
                            .padding(.vertical, Theme.Spacing.xl)
                    } else {
                        if let problem {
                            Label {
                                Text(problem)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                            .font(.footnote)
                            .padding(Theme.Spacing.l)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.orange.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.control, style: .continuous))
                        }

                        VStack(spacing: Theme.Spacing.m) {
                            if cameraAvailable {
                                Button("Scan Receipt", systemImage: "camera.viewfinder") { isShowingCamera = true }
                                    .buttonStyle(KiraProminentButtonStyle())
                            }
                            PhotosPicker(selection: $pickedPhoto, matching: .images, photoLibrary: .shared()) {
                                Label("Choose Photo", systemImage: "photo.on.rectangle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)

                            Button("Enter Items Myself", systemImage: "square.and.pencil", action: startManually)
                                .buttonStyle(.borderless)
                                .padding(.top, Theme.Spacing.xs)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.l)
            }
            .background(Color.kiraBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $isShowingCamera) {
                DocumentCameraView { data in
                    isShowingCamera = false
                    if let data { read(data) }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                pickedPhoto = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        read(data)
                    } else {
                        problem = ReceiptImagePreflight.Rejection.unreadable.message
                    }
                }
            }
            .navigationDestination(item: $draft) { draft in
                ReceiptReviewView(
                    extraction: draft.extraction, image: draft.image, paymentCurrency: expense.currencyCode,
                    onUse: { confirmed in finish(with: scanner.save(confirmed, for: expense, in: context)) },
                    onEnterManually: startManually
                )
            }
            .interactiveDismissDisabled(isReading || draft != nil)
        }
    }

    private func read(_ data: Data) {
        problem = nil
        isReading = true
        Task {
            let outcome = await scanner.read(data)
            isReading = false
            switch outcome {
            case .read(let extraction, let image):
                if extraction.lines.isEmpty {
                    // An extractor that doesn't work line by line has nothing to check here.
                    finish(with: scanner.save(extraction, for: expense, in: context))
                } else {
                    draft = ScanDraft(extraction: extraction, image: image)
                }
            case .rejected(let reason), .failed(let reason):
                problem = reason
            }
        }
    }

    private func startManually() {
        finish(with: SplitBillEditor.makeBill(for: expense, in: context))
    }

    private func finish(with bill: SplitBill) {
        dismiss()
        onCreated(bill)
    }
}

/// VisionKit's document camera: finds the receipt's edges and flattens it.
/// Only the first page is used; several receipts at once aren't supported.
struct DocumentCameraView: UIViewControllerRepresentable {
    var onFinish: (Data?) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onFinish(scan.pageCount > 0 ? scan.imageOfPage(at: 0).jpegData(compressionQuality: 0.9) : nil)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onFinish(nil)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish(nil)
        }
    }
}
