import SwiftData
import SwiftUI

/// Adds or edits one item. Prices can't be negative: the keypad has no minus.
struct SplitItemEditorSheet: View {
    let currency: String
    var item: SplitBillItem?
    var onSave: (_ name: String, _ qty: Int, _ unitPrice: Decimal?, _ total: Decimal) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var qty = 1
    @State private var unitPrice: Decimal?
    @State private var total: Decimal?

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (total ?? -1) >= 0
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Item", text: $name)
                Stepper("Quantity: \(qty)", value: $qty, in: 1...99)
                DecimalField(title: "Price each (optional)", currency: currency, value: $unitPrice)
                DecimalField(title: "Line total", currency: currency, value: $total)
            }
            .navigationTitle(item == nil ? "Add Item" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let total { onSave(name, qty, unitPrice, total) }
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard let item else { return }
                name = item.name
                qty = item.qty
                unitPrice = item.unitPrice
                total = item.total
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Edits the merchant, subtotal, charges and total.
struct SplitTotalsEditorSheet: View {
    let bill: SplitBill

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private struct EditableCharge: Identifiable {
        let id = UUID()
        var label: String
        /// Percent as typed, e.g. 9 for 9%.
        var percent: Decimal?
        var amount: Decimal?
    }

    @State private var merchant = ""
    @State private var currency = ""
    @State private var subtotal: Decimal?
    @State private var total: Decimal?
    @State private var charges: [EditableCharge] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Merchant") {
                    TextField("Merchant", text: $merchant)
                }
                Section {
                    Picker("Currency", selection: $currency) {
                        ForEach(Self.currencyChoices(including: bill.currencyCode), id: \.self) { code in
                            Text(Self.currencyName(code)).tag(code)
                        }
                    }
                    .pickerStyle(.navigationLink)
                } footer: {
                    Text("Changes the label only; amounts aren't converted.")
                }
                Section {
                    DecimalField(title: "Subtotal", currency: currency, value: $subtotal)
                }
                Section {
                    ForEach($charges) { $charge in
                        VStack(spacing: Theme.Spacing.s) {
                            TextField("Label, e.g. GST", text: $charge.label)
                            DecimalField(title: "Rate % (optional)", currency: nil, value: $charge.percent)
                            DecimalField(title: "Amount", currency: currency, value: $charge.amount)
                        }
                    }
                    .onDelete { charges.remove(atOffsets: $0) }
                    Button("Add Charge", systemImage: "plus") {
                        charges.append(EditableCharge(label: "", percent: nil, amount: nil))
                    }
                } header: {
                    Text("Tax and service charges")
                } footer: {
                    Text("Leave this empty if the prices already include tax.")
                }
                Section {
                    DecimalField(title: "Total", currency: currency, value: $total)
                }
            }
            .navigationTitle("Totals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .onAppear {
                merchant = bill.merchant
                currency = bill.currencyCode
                subtotal = bill.subtotal
                total = bill.total
                charges = bill.sortedCharges.map {
                    EditableCharge(label: $0.label, percent: $0.rate.map { $0 * 100 }, amount: $0.amount)
                }
            }
        }
    }

    private func save() {
        let kept = charges.compactMap { charge -> RawExtraction.Charge? in
            guard let amount = charge.amount else { return nil }
            let label = charge.label.trimmingCharacters(in: .whitespaces)
            return RawExtraction.Charge(label: label.isEmpty ? "Charge" : label, rate: charge.percent.map { $0 / 100 }, amount: amount)
        }
        SplitBillEditor.update(bill, merchant: merchant, currency: currency, subtotal: subtotal, total: total, charges: kept, in: context)
        dismiss()
    }

    /// The usual currencies first, then every other ISO code.
    static func currencyChoices(including current: String) -> [String] {
        let common = ["SGD", "MYR", "USD", "EUR", "GBP", "JPY", "AUD", "HKD", "CNY", "THB", "IDR", "KRW", "TWD", "INR"]
        let rest = Locale.commonISOCurrencyCodes.filter { !common.contains($0) }.sorted()
        return (common.contains(current) || rest.contains(current) ? [] : [current]) + common + rest
    }

    static func currencyName(_ code: String) -> String {
        let name = Locale(identifier: "en_SG").localizedString(forCurrencyCode: code) ?? code
        return "\(code) – \(name)"
    }
}

/// A text field for a money amount (or any decimal) that never goes through `Double`.
struct DecimalField: View {
    let title: String
    let currency: String?
    @Binding var value: Decimal?

    @State private var text = ""

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: Theme.Spacing.m)
            if let currency {
                Text(Money.symbol(for: currency)).foregroundStyle(.secondary)
            }
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 140)
        }
        .onAppear { text = value.map { NSDecimalNumber(decimal: $0).stringValue } ?? "" }
        .onChange(of: text) { _, newValue in value = Self.parse(newValue) }
    }

    static func parse(_ text: String) -> Decimal? {
        let normalised = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !normalised.isEmpty else { return nil }
        return Decimal(string: normalised, locale: Locale(identifier: "en_US_POSIX"))
    }
}

/// A searchable list of currencies, the usual ones first.
struct CurrencyPickerSheet: View {
    let selected: String
    var onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var choices: [String] {
        let all = SplitTotalsEditorSheet.currencyChoices(including: selected)
        guard !search.isEmpty else { return all }
        return all.filter { SplitTotalsEditorSheet.currencyName($0).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List(choices, id: \.self) { code in
                Button {
                    onPick(code)
                    dismiss()
                } label: {
                    HStack {
                        Text(SplitTotalsEditorSheet.currencyName(code))
                            .foregroundStyle(.primary)
                        Spacer()
                        if code == selected {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
                .accessibilityAddTraits(code == selected ? .isSelected : [])
            }
            .searchable(text: $search, prompt: "Currency or code")
            .navigationTitle("Currency")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Changes the label only; amounts aren't converted.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, Theme.Spacing.s)
            }
        }
    }
}
