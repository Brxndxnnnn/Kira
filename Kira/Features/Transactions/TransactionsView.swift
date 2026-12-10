import SwiftData
import SwiftUI

struct TransactionsView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Card.name) private var cards: [Card]

    @State private var model = TransactionsViewModel()
    @State private var recategorizing: Expense?
    @State private var deleteCount = 0
    @Namespace private var zoom

    var body: some View {
        @Bindable var model = model
        let sections = model.sections(from: expenses)

        Group {
            if expenses.isEmpty {
                EmptyStateView(
                    symbol: "tray",
                    title: "No transactions yet",
                    message: "Every Apple Pay payment will be logged here automatically. Paid with cash? Add it yourself.",
                    actionTitle: "Add Expense"
                ) { router.isAddingExpense = true }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(sections)
                    .overlay {
                        if sections.isEmpty {
                            EmptyStateView(
                                symbol: "magnifyingglass",
                                title: "No matches",
                                message: "Nothing fits your search and filters.",
                                actionTitle: model.hasActiveFilters ? "Clear Filters" : nil,
                                action: model.hasActiveFilters ? { withAnimation(Theme.Motion.spring) { model.clearFilters() } } : nil
                            )
                        }
                    }
                    .searchable(text: $model.searchText, prompt: "Merchant, category, note or amount")
            }
        }
        .background(Color.kiraBackground)
        .navigationTitle("Transactions")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { filterMenu }
            ToolbarItem(placement: .topBarTrailing) { AddExpenseButton() }
        }
        .navigationDestination(for: Expense.self) { expense in
            ExpenseDetailView(expense: expense)
                .navigationTransition(.zoom(sourceID: expense.persistentModelID, in: zoom))
        }
        .onAppear(perform: applyDebugLaunchOptions)
        .sheet(item: $recategorizing) { expense in
            CategoryPickerSheet(selected: expense.category) { category in
                ExpenseEditor.setCategory(category, for: expense, in: context)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    /// `-openFirst` pushes the newest expense's detail at launch; `-deleteFirst`
    /// deletes it, to see the Undo bar. Debug only.
    private func applyDebugLaunchOptions() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-deleteFirst"), router.recentlyDeleted == nil,
           let first = expenses.first {
            router.recentlyDeleted = ExpenseEditor.delete(first, in: context)
        }
        if ProcessInfo.processInfo.arguments.contains("-openFirst"), router.transactionsPath.isEmpty,
           let first = expenses.first {
            router.transactionsPath = [first]
        }
        #endif
    }

    private func list(_ sections: [DaySection]) -> some View {
        List {
            if model.hasActiveFilters {
                activeFilters
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.expenses) { expense in
                        row(expense)
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(section.title())
                        Spacer()
                        // A day with only foreign-currency payments has no home-currency total to show.
                        if section.expenses.contains(where: \.isHomeCurrency) {
                            Text(Money.format(section.total))
                                .font(.amount(.footnote))
                                .monospacedDigit()
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(nil)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollsToTop(on: router.scrollToTopRequests[.transactions] ?? 0)
        .listSectionSpacing(Theme.Spacing.m)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .kiraAnimation(value: expenses.count)
        .kiraAnimation(value: model.isFiltering)
    }

    private func row(_ expense: Expense) -> some View {
        NavigationLink(value: expense) {
            ExpenseRow(expense: expense)
                .padding(.vertical, 2)
        }
        .matchedTransitionSource(id: expense.persistentModelID, in: zoom)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteCount += 1
                withAnimation(Theme.Motion.spring) {
                    router.recentlyDeleted = ExpenseEditor.delete(expense, in: context)
                }
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                recategorizing = expense
            } label: {
                Label("Category", systemImage: "tag.fill")
            }
            .tint(.accentColor)
        }
    }

    // MARK: Filters

    private var filterMenu: some View {
        @Bindable var model = model
        return Menu {
            Picker("Category", selection: $model.category) {
                Text("All Categories").tag(Category?.none)
                ForEach(categories) { category in
                    Label(category.name, systemImage: category.symbol).tag(Category?.some(category))
                }
            }
            .pickerStyle(.menu)

            if !cards.isEmpty {
                Picker("Card", selection: $model.card) {
                    Text("All Cards").tag(Card?.none)
                    ForEach(cards) { card in
                        Text(card.displayName).tag(Card?.some(card))
                    }
                }
                .pickerStyle(.menu)
            }

            Toggle("Needs Review Only", systemImage: "exclamationmark.circle", isOn: $model.needsReviewOnly)

            if model.hasActiveFilters {
                Divider()
                Button("Clear Filters", systemImage: "xmark.circle", role: .destructive) { model.clearFilters() }
            }
        } label: {
            Image(systemName: model.hasActiveFilters
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease.circle")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(model.hasActiveFilters ? "Filters, active" : "Filters")
    }

    private var activeFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Spacing.s) {
                if model.needsReviewOnly {
                    removableChip("Needs review", symbol: "exclamationmark.circle.fill", color: .orange) {
                        model.needsReviewOnly = false
                    }
                }
                if let category = model.category {
                    removableChip(category.name, symbol: category.symbol, color: category.color) {
                        model.category = nil
                    }
                }
                if let card = model.card {
                    removableChip(card.displayName, symbol: "creditcard.fill", color: card.color) {
                        model.card = nil
                    }
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
        }
    }

    private func removableChip(_ title: String, symbol: String, color: Color, remove: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Theme.Motion.spring) { remove() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(title).foregroundStyle(.primary)
                Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.kiraSurface, in: .capsule)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Remove filter: \(title)")
        .transition(.scale.combined(with: .opacity))
    }
}

#if DEBUG
#Preview("Populated") {
    NavigationStack { TransactionsView() }
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}

#Preview("Empty") {
    NavigationStack { TransactionsView() }
        .environment(AppRouter())
        .modelContainer(SampleData.emptyContainer)
}
#endif
