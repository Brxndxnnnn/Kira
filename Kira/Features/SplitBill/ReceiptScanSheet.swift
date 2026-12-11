import PhotosUI
import SwiftUI
import VisionKit

/// Reads a receipt for the Split Bill sheet: scan it or pick a photo, then
/// check what was read. Hands back the checked receipt; saves nothing. Any
/// failure keeps the user here with the reason, never a half-read receipt.
struct ReceiptScanSheet: View {
    /// The payment's currency, used unless the receipt printed a currency code.
    let currencyCode: String
    /// Splitting a bill needs the items; logging a cash payment needs only the total.
    var purpose: Purpose = .splitBill
    /// Called when the user chooses to type it instead, just before the sheet closes.
    var onEnterManually: (() -> Void)? = nil
    /// What was actually paid, which the split shares out. The receipt's total
    /// is checked against it.
    var paidAmount: Decimal? = nil
    var scanner = ReceiptScanner()
    var onRead: (RawExtraction) -> Void

    enum Purpose {
        case splitBill
        case logPayment
    }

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
                        Text("Scan the receipt")
                            .font(.title2.weight(.semibold))
                        Text(purpose == .splitBill
                             ? "Kira reads the items on your iPhone, then you tap who had each one. The photo isn't saved or sent anywhere."
                             : "Paid in cash? Kira reads the shop, date and total on your iPhone, and you check them before the payment is added. The photo isn't saved or sent anywhere.")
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
                    extraction: draft.extraction, image: draft.image, paymentCurrency: currencyCode,
                    useTitle: purpose == .splitBill ? "Use These Items" : "Use This Receipt",
                    manualTitle: purpose == .splitBill ? "Type the Amounts Instead" : "Type It In Instead",
                    needsItems: purpose == .splitBill,
                    paidAmount: paidAmount,
                    onUse: finish,
                    onEnterManually: {
                        onEnterManually?()
                        dismiss()
                    }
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
                    finish(extraction)
                } else {
                    draft = ScanDraft(extraction: extraction, image: image)
                }
            case .rejected(let reason), .failed(let reason):
                problem = reason
            }
        }
    }

    private func finish(_ extraction: RawExtraction) {
        let clean = extraction.sanitized()
        if purpose == .logPayment {
            guard clean.total != nil || !clean.items.isEmpty else {
                problem = "Kira couldn't find a total on that receipt. Try a sharper photo, or type it in instead."
                draft = nil
                return
            }
            onRead(extraction)
            dismiss()
            return
        }
        guard !clean.items.isEmpty else {
            problem = "Kira didn't find any items with prices on that receipt. Try a sharper photo, or type the amounts instead."
            draft = nil
            return
        }
        onRead(extraction)
        dismiss()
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
