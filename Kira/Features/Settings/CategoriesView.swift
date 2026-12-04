import SwiftData
import SwiftUI

/// Manage categories: add, edit, reorder and delete.
struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    @State private var editing: Category?
    @State private var isAdding = false
    @State private var pendingDelete: Category?
    @State private var deleteCount = 0

    var body: some View {
        List {
            Section {
                ForEach(categories) { category in
                    Button {
                        editing = category
                    } label: {
                        HStack(spacing: Theme.Spacing.m) {
                            CategoryIcon(category: category, size: 36)
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(category.expenses.count)")
                                .font(.subheadline)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .contentTransition(.numericText())
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(category.name), \(category.expenses.count) expenses")
                    .accessibilityHint("Edits the category")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash") { pendingDelete = category }
                            .tint(.red)
                    }
                }
                .onMove(perform: move)
            } footer: {
                Text("The order here is the order categories appear when you pick one. The number is how many expenses use it.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.kiraBackground)
        .kiraAnimation(value: categories.map(\.persistentModelID))
        .navigationTitle("Categories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Category", systemImage: "plus") { isAdding = true }
            }
        }
        .overlay {
            if categories.isEmpty {
                EmptyStateView(
                    symbol: "square.grid.2x2",
                    title: "No categories",
                    message: "Without categories every expense is Uncategorized. Add one to start sorting.",
                    actionTitle: "Add Category",
                    action: { isAdding = true }
                )
            }
        }
        .sheet(isPresented: $isAdding) { CategoryEditorSheet(category: nil) }
        .sheet(item: $editing) { CategoryEditorSheet(category: $0) }
        .confirmationDialog(
            "Delete \(pendingDelete?.name ?? "category")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { category in
            Button("Delete Category", role: .destructive) { delete(category) }
        } message: { category in
            Text(CategoryManager.deletionConsequence(expenses: category.expenses.count, rules: category.rules.count))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = categories
        ordered.move(fromOffsets: source, toOffset: destination)
        CategoryManager.applyOrder(ordered, in: context)
    }

    private func delete(_ category: Category) {
        deleteCount += 1
        withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
            context.delete(category)
            ExpenseEditor.save(context)
        }
    }
}

/// Rules for category edits, kept out of the views so they can be tested.
enum CategoryManager {
    enum NameProblem: Equatable {
        case empty
        case taken
    }

    /// Category names must be unique: Shortcuts and merchant rules refer to categories by name.
    static func problem(withName name: String, editing: Category?, among categories: [Category]) -> NameProblem? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        let clash = categories.contains {
            $0.persistentModelID != editing?.persistentModelID
                && $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
        }
        return clash ? .taken : nil
    }

    @discardableResult
    static func save(name: String, symbol: String, colorHex: String, editing: Category?, in context: ModelContext) -> Category {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let category: Category
        if let editing {
            editing.name = trimmed
            editing.symbol = symbol
            editing.colorHex = colorHex
            category = editing
        } else {
            let last = (try? context.fetch(FetchDescriptor<Category>()))?.map(\.sortOrder).max() ?? -1
            category = Category(name: trimmed, symbol: symbol, colorHex: colorHex, sortOrder: last + 1)
            context.insert(category)
        }
        ExpenseEditor.save(context)
        return category
    }

    static func applyOrder(_ ordered: [Category], in context: ModelContext) {
        for (index, category) in ordered.enumerated() where category.sortOrder != index {
            category.sortOrder = index
        }
        ExpenseEditor.save(context)
    }

    nonisolated static func deletionConsequence(expenses: Int, rules: Int) -> String {
        var parts: [String] = []
        switch expenses {
        case 0: parts.append("No expenses use this category.")
        case 1: parts.append("1 expense will become Uncategorized.")
        default: parts.append("\(expenses) expenses will become Uncategorized.")
        }
        switch rules {
        case 0: break
        case 1: parts.append("1 merchant rule that points to it will be removed.")
        default: parts.append("\(rules) merchant rules that point to it will be removed.")
        }
        return parts.joined(separator: " ")
    }
}

struct CategoryEditorSheet: View {
    let category: Category?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var categories: [Category]

    @State private var name: String
    @State private var symbol: String
    @State private var colorHex: String
    @State private var saveCount = 0
    @FocusState private var nameFocused: Bool

    init(category: Category?) {
        self.category = category
        _name = State(initialValue: category?.name ?? "")
        _symbol = State(initialValue: category?.symbol ?? "tag.fill")
        _colorHex = State(initialValue: category?.colorHex ?? Palette.mint)
    }

    private var problem: CategoryManager.NameProblem? {
        CategoryManager.problem(withName: name, editing: category, among: categories)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Theme.Spacing.m) {
                        CategoryIcon(symbol: symbol, color: Color(hex: colorHex), size: 72)
                            .contentTransition(.symbolEffect(.replace))
                            .kiraAnimation(Theme.Motion.snappy, value: symbol)
                            .kiraAnimation(Theme.Motion.snappy, value: colorHex)
                        TextField("Name", text: $name)
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .focused($nameFocused)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Spacing.s)
                } footer: {
                    if problem == .taken {
                        Label("Another category already has this name.", systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section("Colour") {
                    ColorSwatchPicker(selection: $colorHex)
                        .padding(.vertical, Theme.Spacing.xs)
                }

                Section("Icon") {
                    SymbolPicker(selection: $symbol, color: Color(hex: colorHex))
                        .padding(.vertical, Theme.Spacing.xs)
                }
            }
            .navigationTitle(category == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        CategoryManager.save(name: name, symbol: symbol, colorHex: colorHex, editing: category, in: context)
                        saveCount += 1
                        dismiss()
                    }
                    .disabled(problem != nil)
                }
            }
            .onAppear { if category == nil { nameFocused = true } }
        }
        .sensoryFeedback(.success, trigger: saveCount)
    }
}

#if DEBUG
#Preview("List") {
    NavigationStack { CategoriesView() }
        .modelContainer(SampleData.previewContainer)
}

#Preview("New") {
    CategoryEditorSheet(category: nil)
        .modelContainer(SampleData.previewContainer)
}
#endif
