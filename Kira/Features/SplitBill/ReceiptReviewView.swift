import SwiftUI

/// Check-the-scan: what Kira read, beside the photo, before anything is saved.
/// The items come first, then the charges and total with whether they add up.
/// Every other line is folded away with the reason it isn't counted, and opens
/// by itself when the figures don't add up, since a hidden line is usually why.
struct ReceiptReviewView: View {
    @State var extraction: RawExtraction
    let image: Data
    /// The payment's currency, used unless the receipt printed a currency code.
    let paymentCurrency: String
    var useTitle = "Use These Items"
    var manualTitle = "Type the Amounts Instead"
    /// Splitting needs items; logging a payment can go on a total alone.
    var needsItems = true
    /// What was actually paid. The split shares this out, so a receipt total
    /// that differs is spelled out here.
    var paidAmount: Decimal? = nil
    var onUse: (RawExtraction) -> Void
    var onEnterManually: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowingPhoto = false
    /// Opened by the user. Starts shut on every scan; a mismatch opens it anyway.
    @State private var isFoldOpen = false

    private var currency: String {
        extraction.currencyIsExplicit ? (extraction.currency ?? paymentCurrency) : paymentCurrency
    }

    private var layout: ReceiptReviewLayout { ReceiptReviewLayout(extraction, currency: currency) }

    private var warnings: [ReceiptWarning] {
        ReceiptValidator.validate(
            extraction.sanitized(), currency: currency,
            // Only comparable in the same currency.
            paidAmount: currency == paymentCurrency ? paidAmount : nil,
            paidCurrency: paymentCurrency
        )
            .filter { $0.code != .missingSubtotal || extraction.items.isEmpty == false }
    }

    /// Warnings the add-up check under the total doesn't already explain.
    private var otherWarnings: [ReceiptWarning] {
        let explained: Set<ReceiptWarning.Code> = [.itemsSumMismatch, .totalMismatch, .missingTotal, .noItems]
        return warnings.filter { !explained.contains($0.code) }
    }

    private var motion: Animation { reduceMotion ? .easeInOut(duration: 0.2) : Theme.Motion.snappy }

    var body: some View {
        let layout = layout
        let foldShown = isFoldOpen || layout.startsOpen
        ScrollViewReader { proxy in
            List {
                Section {
                    photo
                }
                itemsSection(layout)
                chargesSection(layout, proxy: proxy)
                if layout.hasFoldedLines {
                    foldSection(layout, shown: foldShown)
                }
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

    /// The only lines people share out.
    private func itemsSection(_ layout: ReceiptReviewLayout) -> some View {
        Section {
            if layout.noItemsFound {
                Text("Kira couldn't tell which lines are items. Tap the ones that are in the list below.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(layout.items) { line in
                row(line, tapTo: .ignored, note: nil)
            }
        } header: {
            HStack {
                Text("\(layout.items.count) \(layout.items.count == 1 ? "Item" : "Items")")
                Spacer()
                Text(Self.currencyName(currency))
            }
        } footer: {
            if !layout.noItemsFound {
                Text("Tap an item to leave it out. Next you'll tap who had each one.")
            }
        }
    }

    /// Charges, the total, and whether they add up, updated as lines change.
    private func chargesSection(_ layout: ReceiptReviewLayout, proxy: ScrollViewProxy) -> some View {
        Section {
            ForEach(layout.charges) { line in
                row(line, tapTo: .ignored, note: line.kind == .includedCharge ? "already in the prices" : nil)
            }
            if let total = layout.total {
                row(total, tapTo: .ignored, note: nil, bold: true)
            } else {
                HStack {
                    Text("Total")
                    Spacer()
                    Text("Not found").foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.semibold))
            }
            check(layout.check, proxy: proxy)
            ForEach(otherWarnings, id: \.self) { warning in
                Label(message(for: warning), systemImage: warning.code.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(warning.code.isError ? .red : .orange)
            }
        } header: {
            Text("Charges and Total")
        }
    }

    @ViewBuilder private func check(_ check: ReceiptReviewLayout.Check, proxy: ScrollViewProxy) -> some View {
        switch check {
        case .matches:
            Label("Matches the receipt", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case let .mismatch(counted, printed):
            let gap = Money.format(abs(printed - counted), currency: currency)
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Label(
                    "Items and charges come to \(Money.format(counted, currency: currency)), but the receipt says \(Money.format(printed, currency: currency)): \(gap) \(counted < printed ? "missing" : "too much").",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
                Button("Review Lines") {
                    withAnimation(motion) { proxy.scrollTo(Self.foldID, anchor: .top) }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
            }
            .font(.caption)
        case .noTotal:
            Label("Kira couldn't read the receipt's total. Check the lines below.", systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private static let foldID = "notCounted"

    /// Everything not counted, folded into one row that says how many.
    private func foldSection(_ layout: ReceiptReviewLayout, shown: Bool) -> some View {
        Section {
            Button {
                withAnimation(motion) { isFoldOpen.toggle() }
            } label: {
                HStack(spacing: Theme.Spacing.m) {
                    Image(systemName: shown ? "chevron.up" : "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(layout.foldedTitle)
                        .font(.subheadline)
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Kept open while the figures don't add up, so the likely cause stays in view.
            .disabled(layout.startsOpen)
            .accessibilityLabel(layout.foldedTitle)
            .accessibilityValue(shown ? "Expanded" : "Collapsed")
            .accessibilityHint(layout.startsOpen ? "Stays open until the figures add up" : (shown ? "Double tap to collapse" : "Double tap to expand"))
            .id(Self.foldID)

            if shown {
                ForEach(layout.excluded) { excluded in
                    row(excluded.line, tapTo: .item, note: excluded.reason.label, muted: true)
                }
                ForEach(layout.otherText) { line in
                    // Lines without a price are shown for context only.
                    Text(verbatim: line.text)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        } footer: {
            if shown {
                Text("Tap a line to count it as an item, or use its label to say what it is.")
            }
        }
    }

    /// A warning in words, with the actual amounts where they help.
    private func message(for warning: ReceiptWarning) -> String {
        if warning.code == .paymentMismatch, let total = extraction.total, let paidAmount {
            let paid = Money.format(paidAmount, currency: currency)
            return "The receipt says \(Money.format(total, currency: currency)), but you paid \(paid). The split will share out the \(paid) you paid."
        }
        return warning.code.message
    }

    /// Sets what a line is. A receipt has one subtotal and one total, so choosing
    /// either for a line leaves out the line that had it before.
    private func setKind(_ kind: ReceiptLine.Kind, for id: Int) {
        withAnimation(motion) {
            if kind == .total || kind == .subtotal {
                for index in extraction.lines.indices where extraction.lines[index].kind == kind && extraction.lines[index].id != id {
                    extraction.lines[index].kind = .ignored
                }
            }
            if let index = extraction.lines.firstIndex(where: { $0.id == id }) {
                extraction.lines[index].kind = kind
            }
            extraction.reassemble()
        }
    }

    /// One priced line. Tapping it moves it (`tapTo`: out of the items, or into
    /// them); the label on the right says what it is. `note` says why a line
    /// isn't counted, or that a tax is already in the prices.
    private func row(_ line: ReceiptLine, tapTo: ReceiptLine.Kind, note: String?, bold: Bool = false, muted: Bool = false) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Button {
                setKind(tapTo, for: line.id)
            } label: {
                HStack(spacing: Theme.Spacing.m) {
                    Image(systemName: symbol(for: line.kind))
                        .font(.title3)
                        .foregroundStyle(muted ? Color.secondary : Color.accentColor)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: line.text)
                            .font(bold ? .subheadline.weight(.semibold) : .subheadline)
                            .foregroundStyle(muted ? .secondary : .primary)
                            .multilineTextAlignment(.leading)
                        if let note {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: Theme.Spacing.s)
                    Text(Money.format(line.amount ?? 0, currency: currency))
                        .font(bold ? .subheadline.weight(.semibold) : .subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(muted ? .secondary : .primary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(line.text)
            .accessibilityValue(note.map { "\(line.kind.label), \($0)" } ?? line.kind.label)
            .accessibilityHint(tapTo == .item ? "Counts this line as an item" : "Leaves this line out")

            Menu {
                Picker("This line is", selection: Binding(
                    get: { line.kind },
                    set: { setKind($0, for: line.id) }
                )) {
                    ForEach(ReceiptLine.Kind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
            } label: {
                Text(line.kind.label)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.kiraFill, in: .capsule)
            }
            .accessibilityLabel("What this line is: \(line.kind.label)")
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
