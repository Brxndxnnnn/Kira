import SwiftUI

/// Check-the-scan: every line Kira read, beside the photo, before anything is
/// saved. Tap a line to include or leave it out; use its label to say what it is.
struct ReceiptReviewView: View {
    @State var extraction: RawExtraction
    let image: Data
    /// The payment's currency, used unless the receipt printed a currency code.
    let paymentCurrency: String
    var useTitle = "Use These Items"
    var manualTitle = "Type the Amounts Instead"
    /// Splitting needs items; logging a payment can go on a total alone.
    var needsItems = true
    var onUse: (RawExtraction) -> Void
    var onEnterManually: () -> Void

    @State private var isShowingPhoto = false

    private var currency: String {
        extraction.currencyIsExplicit ? (extraction.currency ?? paymentCurrency) : paymentCurrency
    }

    private var warnings: [ReceiptWarning] {
        ReceiptValidator.validate(extraction.sanitized(), currency: currency, paidCurrency: paymentCurrency)
            .filter { $0.code != .missingSubtotal || extraction.items.isEmpty == false }
    }

    var body: some View {
        List {
            Section {
                photo
            }

            Section {
                summary
            }

            Section {
                ForEach($extraction.lines) { $line in
                    row(for: $line)
                }
            } header: {
                Text("What Kira read")
            } footer: {
                Text("Tap a line to include it or leave it out. Use the label on the right to say what it is, for example Total or Tax / charge. Next you'll tap who had each item.")
            }
        }
        .navigationTitle("Check the Scan")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Theme.Spacing.s) {
                Button(useTitle, systemImage: "checkmark") {
                    var confirmed = extraction
                    // The user has now seen the currency; keep it if the receipt printed one.
                    confirmed.currency = currency
                    onUse(confirmed)
                }
                .buttonStyle(KiraProminentButtonStyle())
                // Errors (a negative price, a rate out of range…) must be fixed first.
                .disabled((needsItems ? extraction.items.isEmpty : extraction.total == nil && extraction.items.isEmpty)
                          || warnings.contains { $0.code.isError })
                Button(manualTitle, action: onEnterManually)
                    .font(.footnote)
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
            .background(.bar)
        }
        .fullScreenCover(isPresented: $isShowingPhoto) {
            NavigationStack {
                ScrollView([.horizontal, .vertical]) {
                    if let uiImage = UIImage(data: image) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: UIScreen.main.bounds.width * 2)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isShowingPhoto = false }
                    }
                }
            }
        }
    }

    // MARK: - Parts

    @ViewBuilder private var photo: some View {
        if let uiImage = UIImage(data: image) {
            Button { isShowingPhoto = true } label: {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 240)
                    .clipShape(.rect(cornerRadius: Theme.Radius.control))
                    .overlay(alignment: .bottomTrailing) {
                        Label("Zoom", systemImage: "arrow.up.left.and.arrow.down.right")
                            .labelStyle(.iconOnly)
                            .padding(8)
                            .background(.thinMaterial, in: .circle)
                            .padding(8)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Receipt photo")
            .accessibilityHint("Opens the photo larger to compare with the lines below")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Text("\(extraction.items.count) \(extraction.items.count == 1 ? "item" : "items")")
                    .font(.headline)
                Spacer()
                Text(Self.currencyName(currency))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            figure("Items add up to", extraction.items.reduce(Decimal.zero) { $0 + $1.total })
            figure("Subtotal", extraction.subtotal)
            ForEach(Array(extraction.charges.enumerated()), id: \.offset) { _, charge in
                figure(charge.label, charge.amount, verbatim: true)
            }
            figure("Total", extraction.total, bold: true)
            if addsUp {
                Label("The figures add up.", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
            ForEach(warnings, id: \.self) { warning in
                Label(warning.code.message, systemImage: warning.code.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(warning.code.isError ? .red : .orange)
            }
        }
    }

    /// Items match the subtotal and the charges make the total, with nothing to warn about.
    private var addsUp: Bool {
        extraction.total != nil && !extraction.items.isEmpty && warnings.isEmpty
    }

    private func figure(_ label: String, _ value: Decimal?, bold: Bool = false, verbatim: Bool = false) -> some View {
        HStack {
            if verbatim { Text(verbatim: label) } else { Text(label) }
            Spacer()
            Text(value.map { Money.format($0, currency: currency) } ?? "Not found")
                .monospacedDigit()
                .foregroundStyle(value == nil ? .secondary : .primary)
        }
        .font(bold ? .subheadline.weight(.semibold) : .subheadline)
    }

    @ViewBuilder private func row(for line: Binding<ReceiptLine>) -> some View {
        let value = line.wrappedValue
        if let amount = value.amount {
            HStack(spacing: Theme.Spacing.m) {
                Button {
                    line.wrappedValue.kind = value.kind == .ignored ? .item : .ignored
                    extraction.reassemble()
                } label: {
                    HStack(spacing: Theme.Spacing.m) {
                        Image(systemName: symbol(for: value.kind))
                            .font(.title3)
                            .foregroundStyle(value.kind == .ignored ? Color.secondary : Color.accentColor)
                            .accessibilityHidden(true)
                        Text(verbatim: value.text)
                            .font(.subheadline)
                            .strikethrough(value.kind == .ignored)
                            .foregroundStyle(value.kind == .ignored ? .secondary : .primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: Theme.Spacing.s)
                        Text(Money.format(amount, currency: currency))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(value.kind == .ignored ? .secondary : .primary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(value.text)
                .accessibilityValue(value.kind.label)
                .accessibilityHint(value.kind == .ignored ? "Includes this line as an item" : "Leaves this line out")

                Menu {
                    Picker("This line is", selection: Binding(
                        get: { line.wrappedValue.kind },
                        set: { line.wrappedValue.kind = $0; extraction.reassemble() }
                    )) {
                        ForEach(ReceiptLine.Kind.allCases, id: \.self) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                } label: {
                    Text(value.kind.label)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.kiraFill, in: .capsule)
                }
                .accessibilityLabel("What this line is: \(value.kind.label)")
            }
        } else {
            // Lines without a price are shown for context only.
            Text(verbatim: value.text)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    static func currencyName(_ code: String) -> String {
        let name = Locale(identifier: "en_SG").localizedString(forCurrencyCode: code) ?? code
        return "\(code) – \(name)"
    }

    private func symbol(for kind: ReceiptLine.Kind) -> String {
        switch kind {
        case .item: "checkmark.circle.fill"
        case .subtotal: "sum"
        case .charge: "percent"
        case .includedCharge: "info.circle"
        case .total: "equal.circle.fill"
        case .ignored: "circle"
        }
    }
}
