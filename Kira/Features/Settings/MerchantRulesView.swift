import SwiftData
import SwiftUI

/// Manage the rules that sort merchants into categories. Kira writes these
/// itself whenever a category is corrected by hand; they can also be added here.
struct MerchantRulesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \MerchantRule.pattern) private var rules: [MerchantRule]

    @State private var editing: MerchantRule?
    @State private var isAdding = false
    @State private var deleteCount = 0

    private var merchantRules: [MerchantRule] { rules.filter { !$0.forTransfers } }
    private var transferRules: [MerchantRule] { rules.filter(\.forTransfers) }

    var body: some View {
        List {
            if !merchantRules.isEmpty {
                Section {
                    ForEach(merchantRules) { rule in
                        row(rule, label: "Merchants containing \(rule.pattern) go to \(rule.category.displayName)")
                    }
                    .onDelete { delete(at: $0, from: merchantRules) }
                } footer: {
                    Text("A payment whose merchant name contains the text goes to that category. When several rules match, the longest one wins. Rules apply to new payments, not ones already logged.")
                }
            }
            if !transferRules.isEmpty {
                Section {
                    ForEach(transferRules) { rule in
                        row(rule, label: "Transfers to \(rule.pattern) go to \(rule.category.displayName)")
                    }
                    .onDelete { delete(at: $0, from: transferRules) }
                } header: {
                    Text("Transfers")
                } footer: {
                    Text("Made with \u{201C}Always\u{201D} on a transfer. They match the person\u{2019}s exact name and only apply to transfers.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.kiraBackground)
        .kiraAnimation(value: rules.map(\.persistentModelID))
        .navigationTitle("Merchant Rules")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Rule", systemImage: "plus") { isAdding = true }
            }
        }
        .overlay {
            if rules.isEmpty {
                EmptyStateView(
                    symbol: "wand.and.stars",
                    title: "No rules yet",
                    message: "Kira learns as you go: change an expense's category and the merchant is remembered. You can also add a rule yourself.",
                    actionTitle: "Add Rule",
                    action: { isAdding = true }
                )
            }
        }
        .sheet(isPresented: $isAdding) { MerchantRuleEditorSheet(rule: nil) }
        .sheet(item: $editing) { MerchantRuleEditorSheet(rule: $0) }
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    private func row(_ rule: MerchantRule, label: String) -> some View {
        Button {
            editing = rule
        } label: {
            HStack(spacing: Theme.Spacing.m) {
                CategoryIcon(category: rule.category, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.pattern)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(rule.category.displayName)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHint("Edits the rule")
    }

    private func delete(at offsets: IndexSet, from list: [MerchantRule]) {
        deleteCount += 1
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            offsets.map { list[$0] }.forEach(context.delete)
            ExpenseEditor.save(context)
        }
    }
}

enum MerchantRuleManager {
    /// Creates or updates a rule. Patterns are unique within merchant rules and
    /// within transfer rules, so saving a pattern that another rule of the same
    /// kind already uses replaces that rule. A new rule is a merchant rule; an
    /// edited one keeps its kind.
    @discardableResult
    static func save(pattern: String, category: Category, editing: MerchantRule?, in context: ModelContext) -> MerchantRule? {
        let normalized = MerchantRule.normalize(pattern)
        guard !normalized.isEmpty else { return nil }
        let forTransfers = editing?.forTransfers ?? false
        let all = ((try? context.fetch(FetchDescriptor<MerchantRule>())) ?? []).filter { $0.forTransfers == forTransfers }
        let rule: MerchantRule
        if let editing {
            editing.pattern = normalized
            editing.category = category
            rule = editing
        } else if let existing = all.first(where: { $0.pattern == normalized }) {
            existing.category = category
            rule = existing
        } else {
            rule = MerchantRule(pattern: normalized, category: category)
            context.insert(rule)
        }
        rule.createdAt = .now
        all.filter { $0.pattern == normalized && $0.persistentModelID != rule.persistentModelID }
            .forEach(context.delete)
        ExpenseEditor.save(context)
        return rule
    }
}

struct MerchantRuleEditorSheet: View {
    let rule: MerchantRule?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var pattern: String
    @State private var category: Category?
    @State private var saveCount = 0
    @FocusState private var patternFocused: Bool

    init(rule: MerchantRule?) {
        self.rule = rule
        _pattern = State(initialValue: rule?.pattern ?? "")
        _category = State(initialValue: rule?.category)
    }

    private var canSave: Bool {
        !MerchantRule.normalize(pattern).isEmpty && category != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. toast box", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($patternFocused)
                } header: {
                    Text("Merchant name contains")
                } footer: {
                    Text("Capitals don't matter. Part of a name is enough: “grab” matches Grab and GrabFood.")
                }

                Section("Goes to") {
                    ForEach(categories) { item in
                        let isSelected = item.persistentModelID == category?.persistentModelID
                        Button {
                            category = item
                        } label: {
                            HStack(spacing: Theme.Spacing.m) {
                                CategoryIcon(category: item, size: 32)
                                Text(item.name).foregroundStyle(.primary)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.tint)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .kiraAnimation(Theme.Motion.snappy, value: category?.persistentModelID)
            .sensoryFeedback(.selection, trigger: category?.persistentModelID)
            .navigationTitle(rule == nil ? "New Rule" : "Edit Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let category else { return }
                        MerchantRuleManager.save(pattern: pattern, category: category, editing: rule, in: context)
                        saveCount += 1
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear { if rule == nil { patternFocused = true } }
        }
        .sensoryFeedback(.success, trigger: saveCount)
    }
}

#if DEBUG
#Preview("Empty") {
    NavigationStack { MerchantRulesView() }
        .modelContainer(SampleData.emptyContainer)
}

#Preview("New") {
    MerchantRuleEditorSheet(rule: nil)
        .modelContainer(SampleData.previewContainer)
}
#endif
