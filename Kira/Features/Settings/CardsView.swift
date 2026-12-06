import SwiftData
import SwiftUI

/// Manage the cards Kira has seen. Cards are created automatically the first
/// time Wallet reports a new card name; here they get a nickname and a colour.
struct CardsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Card.name) private var cards: [Card]

    @State private var editing: Card?
    @State private var pendingDelete: Card?
    @State private var deleteCount = 0

    private var ordered: [Card] {
        cards.sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
    }

    var body: some View {
        List {
            if !cards.isEmpty {
                Section {
                    ForEach(ordered) { card in
                        Button {
                            editing = card
                        } label: {
                            HStack(spacing: Theme.Spacing.m) {
                                CardGlyph(color: card.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.displayName)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(subtitle(for: card))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(card.displayName), \(subtitle(for: card))")
                        .accessibilityHint("Edits the card")
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", systemImage: "trash") { pendingDelete = card }
                                .tint(.red)
                        }
                    }
                } footer: {
                    Text("Kira adds a card the first time you pay with it.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.kiraBackground)
        .kiraAnimation(value: cards.map(\.persistentModelID))
        .navigationTitle("Cards & Accounts")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if cards.isEmpty {
                EmptyStateView(
                    symbol: "creditcard",
                    title: "Nothing here yet",
                    message: "Cards and accounts appear here on their own, the first time each one is used with Apple Pay, PayNow or PayLah!."
                )
            }
        }
        .sheet(item: $editing) { CardEditorSheet(card: $0) }
        .confirmationDialog(
            "Delete \(pendingDelete?.displayName ?? "card")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { card in
            Button("Delete Card", role: .destructive) { delete(card) }
        } message: { card in
            Text(CardsView.deletionConsequence(payments: card.expenses.count))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    private func subtitle(for card: Card) -> String {
        var parts: [String] = []
        let count = card.expenses.count
        parts.append(count == 1 ? "1 payment" : "\(count) payments")
        if let last = card.lastUsedAt {
            parts.append("last used \(last.formatted(.dateTime.day().month(.abbreviated)))")
        }
        return parts.joined(separator: " · ")
    }

    nonisolated static func deletionConsequence(payments: Int) -> String {
        let kept: String
        switch payments {
        case 0: kept = "No payments use this card."
        case 1: kept = "Its 1 payment is kept, without a card."
        default: kept = "Its \(payments) payments are kept, without a card."
        }
        return kept + " If you pay with this card again, Kira adds it back."
    }

    private func delete(_ card: Card) {
        deleteCount += 1
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            context.delete(card)
            ExpenseEditor.save(context)
        }
    }
}

/// Small card-shaped swatch.
struct CardGlyph: View {
    let color: Color
    var width: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.16, style: .continuous)
            .fill(color.gradient)
            .frame(width: width, height: width * 0.64)
            .overlay(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(.white.opacity(0.55))
                    .frame(width: width * 0.22, height: width * 0.14)
                    .padding(width * 0.12)
            }
            .accessibilityHidden(true)
    }
}

struct CardEditorSheet: View {
    let card: Card

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var nickname: String
    @State private var colorHex: String
    @State private var saveCount = 0

    init(card: Card) {
        self.card = card
        _nickname = State(initialValue: card.nickname ?? "")
        _colorHex = State(initialValue: card.colorHex)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Theme.Spacing.m) {
                        CardGlyph(color: Color(hex: colorHex), width: 120)
                            .kiraAnimation(Theme.Motion.snappy, value: colorHex)
                        Text(nickname.trimmingCharacters(in: .whitespaces).isEmpty ? card.name : nickname)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Spacing.s)
                }

                Section {
                    TextField("Nickname", text: $nickname)
                        .textInputAutocapitalization(.words)
                    LabeledContent("Name in Wallet", value: card.name)
                } footer: {
                    Text("The nickname is what Kira shows. The Wallet name is how Kira recognises the card and can't be changed.")
                }

                Section("Colour") {
                    ColorSwatchPicker(selection: $colorHex)
                        .padding(.vertical, Theme.Spacing.xs)
                }
            }
            .navigationTitle("Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                        card.nickname = trimmed.isEmpty ? nil : trimmed
                        card.colorHex = colorHex
                        ExpenseEditor.save(context)
                        saveCount += 1
                        dismiss()
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: saveCount)
    }
}

#if DEBUG
#Preview("Cards") {
    NavigationStack { CardsView() }
        .modelContainer(SampleData.previewContainer)
}

#Preview("Empty") {
    NavigationStack { CardsView() }
        .modelContainer(SampleData.emptyContainer)
}
#endif
