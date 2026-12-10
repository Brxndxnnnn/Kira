import SwiftData
import SwiftUI

/// Fast entry sheet: big amount typed on the number pad, and just enough detail.
/// With `editing` set it edits that expense instead of creating one.
struct ExpenseEditorSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Card.name) private var cards: [Card]

    @State private var model: ExpenseEditorViewModel
    @State private var rejectedKeyCount = 0
    @State private var savedCount = 0
    @FocusState private var focusedField: Field?
    /// What the amount field holds; kept in step with `model.entry`, which decides what's allowed.
    @State private var amountText: String

    @Environment(\.openURL) private var openURL

    /// "2 of 5" while working through transfers waiting for their amount.
    private let position: String?
    /// Whether another transfer waits after this one, so saving moves on to it.
    private let hasNext: Bool
    /// Called after a successful save, before the sheet closes.
    private let onSaved: (() -> Void)?

    private enum Field { case amount, merchant, note }

    /// Whether the form started from a draft, whose category is guessed once it opens.
    private let fromDraft: Bool

    init(editing: Expense? = nil, draft: ExpenseDraft? = nil, position: String? = nil, hasNext: Bool = false, onSaved: (() -> Void)? = nil) {
        let model = ExpenseEditorViewModel(editing: editing, draft: draft)
        fromDraft = editing == nil && draft != nil
        _model = State(initialValue: model)
        _amountText = State(initialValue: model.entry.text)
        self.position = position
        self.hasNext = hasNext
        self.onSaved = onSaved
    }

    /// The transfer being completed, when it only lacks its amount.
    private var awaiting: Expense? { model.editing.flatMap { $0.isAwaitingAmount ? $0 : nil } }

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: Theme.Spacing.l) {
                        if let awaiting { awaitingHeader(awaiting) }
                        amountDisplay
                        categoryStrip
                        detailsCard
                    }
                    .padding(.top, Theme.Spacing.s)
                    .padding(.bottom, Theme.Spacing.l)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)

                // Rides on top of the keyboard, so an amount can be typed and saved
                // without closing it.
                Button(saveTitle, action: save)
                    .buttonStyle(KiraProminentButtonStyle())
                    .disabled(!model.canSave)
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.top, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.s)
                    .background(.bar)
            }
            .background(Color.kiraBackground)
            .kiraAnimation(value: focusedField)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if focusedField != nil {
                        Button("Done") { focusedField = nil }
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .onAppear {
            if fromDraft {
                // From a receipt: guess the category from the shop, as for a captured
                // payment, and leave the keyboard down so every field can be checked.
                if model.category == nil, !model.merchant.isEmpty {
                    model.category = try? Categorizer.category(for: model.merchant, in: context)
                }
                if model.entry.value == 0 { focusedField = .amount }
                return
            }
            // A new expense starts with its amount, and so does a transfer that only
            // lacks one; any other edit waits for a tap.
            if !model.isEditing || awaiting != nil { focusedField = .amount }
        }
        .onChange(of: amountText) { _, typed in
            if model.entry.replace(with: typed) {
                // "05" is "5": show what was kept.
                if amountText != model.entry.text { amountText = model.entry.text }
            } else {
                rejectedKeyCount += 1
                amountText = model.entry.text
            }
        }
        .sensoryFeedback(.error, trigger: rejectedKeyCount)
        .sensoryFeedback(.success, trigger: savedCount)
    }

    private var title: String {
        if let position { return "Payment \(position)" }
        if awaiting != nil { return "Add Amount" }
        return model.isEditing ? "Edit Expense" : "New Expense"
    }

    private var saveTitle: String {
        if hasNext { return "Save and Next" }
        return model.isEditing ? "Save Changes" : "Add Expense"
    }

    /// When and with what the payment was made, so it can be found in the app's history.
    private func awaitingHeader(_ expense: Expense) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            Text(expense.awaitingAmountPrompt)
                .font(.subheadline.weight(.semibold))
            Text("Find the amount in \(expense.source.label)'s History.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if expense.source == .payLah {
                Button("Open PayLah!", systemImage: "arrow.up.forward.app.fill") { openPayLah() }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, 7)
                    .background(.tint.opacity(0.14), in: .capsule)
                    .buttonStyle(PressableStyle())
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Theme.Spacing.l)
    }

    /// Tries PayLah!'s own links, then its App Store page, which offers Open when it's installed.
    private func openPayLah(_ candidates: [URL] = PayLahLink.candidates) {
        guard let url = candidates.first else {
            openURL(PayLahLink.appStore)
            return
        }
        openURL(url) { accepted in
            if !accepted { openPayLah(Array(candidates.dropFirst())) }
        }
    }

    private var amountDisplay: some View {
        Text(model.entry.display(currency: model.currencyCode))
            .font(.heroAmount(size: 60))
            .monospacedDigit()
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .foregroundStyle(model.entry.isEmpty ? .secondary : .primary)
            .contentTransition(.numericText())
            .kiraAnimation(Theme.Motion.snappy, value: model.entry)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.vertical, Theme.Spacing.xs)
            .modifier(ShakeEffect(shakes: reduceMotion ? 0 : CGFloat(rejectedKeyCount)))
            .animation(reduceMotion ? nil : .linear(duration: 0.3), value: rejectedKeyCount)
            .accessibilityHidden(true)
            .overlay {
                // The field itself is invisible: the formatted amount above is what
                // shows. It covers the amount, so tapping the amount types into it.
                TextField("", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .amount)
                    .foregroundStyle(.clear)
                    .tint(.clear)
                    .multilineTextAlignment(.center)
                    .font(.heroAmount(size: 60))
                    .accessibilityLabel("Amount")
                    .accessibilityValue(Money.format(model.entry.value, currency: model.currencyCode))
            }
    }

    private var detailsCard: some View {
        @Bindable var model = model
        return KiraCard(padding: 0) {
            VStack(spacing: 0) {
                fieldRow(symbol: "storefront.fill") {
                    TextField("Merchant (optional)", text: $model.merchant)
                        .focused($focusedField, equals: .merchant)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { focusedField = nil }
                }
                Divider().padding(.leading, 52)
                fieldRow(symbol: "calendar") {
                    DatePicker("Date", selection: $model.date, in: ...Date.now)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Date")
                }
                if !cards.isEmpty {
                    Divider().padding(.leading, 52)
                    fieldRow(symbol: "creditcard.fill") {
                        Picker("Paid with", selection: $model.card) {
                            Text("Cash or other").tag(Card?.none)
                            ForEach(cards) { card in
                                Text(card.displayName).tag(Card?.some(card))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, -12)
                        .accessibilityLabel("Paid with")
                    }
                }
                Divider().padding(.leading, 52)
                fieldRow(symbol: "note.text") {
                    TextField("Note (optional)", text: $model.note, axis: .vertical)
                        .focused($focusedField, equals: .note)
                        .lineLimit(1...3)
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
    }

    private func fieldRow<Content: View>(symbol: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            content()
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Spacing.s) {
                ForEach(categories) { category in
                    let isSelected = model.category?.persistentModelID == category.persistentModelID
                    Button {
                        withAnimation(Theme.Motion.resolve(Theme.Motion.snappy, reduceMotion: reduceMotion)) {
                            model.category = isSelected ? nil : category
                        }
                    } label: {
                        Chip(title: category.name, symbol: category.symbol, color: category.color, isSelected: isSelected)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, Theme.Spacing.l)
        }
        .sensoryFeedback(.selection, trigger: model.category?.persistentModelID)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Category")
    }

    private func save() {
        guard model.save(in: context) != nil else { return }
        savedCount += 1
        onSaved?()
        dismiss()
    }
}

/// Horizontal shake used when the keypad rejects a key.
private struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat

    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(shakes * .pi * 4), y: 0))
    }
}

#if DEBUG
#Preview("New") {
    Color.kiraBackground
        .sheet(isPresented: .constant(true)) { ExpenseEditorSheet() }
        .modelContainer(SampleData.previewContainer)
}

#Preview("Edit") {
    Color.kiraBackground
        .sheet(isPresented: .constant(true)) { ExpenseEditorSheet(editing: SampleData.anyExpense) }
        .modelContainer(SampleData.previewContainer)
}
#endif
