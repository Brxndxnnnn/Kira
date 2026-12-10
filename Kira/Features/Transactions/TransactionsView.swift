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
    /// Side by side on a wide screen (an unfolded iPhone Duo, an iPad): the
    /// list on the left, the selected payment on the right.
    @State private var isWide = false
    @State private var selected: Expense?

    /// From this width the list and a payment sit side by side, as on Home.
    nonisolated static let sideBySideWidth: CGFloat = 700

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
            } else if isWide {
                HStack(spacing: 0) {
                    listWithOverlay(sections)
                        .frame(maxWidth: .infinity)
                    Divider()
                    detailPane(sections)
                        .frame(maxWidth: .infinity)
                }
            } else {
                listWithOverlay(sections)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= Self.sideBySideWidth } action: { isWide = $0 }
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
        .onAppear {
            // The list opens on this month.
            if model.month == nil { model.month = .now }
            applyDebugLaunchOptions()
        }
        .sheet(item: $recategorizing) { expense in
            CategoryPickerSheet(selected: expense.category) { category in
                ExpenseEditor.setCategory(category, for: expense, in: context)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: deleteCount)
    }

    private func listWithOverlay(_ sections: [DaySection]) -> some View {
        @Bindable var model = model
        return list(sections)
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

    /// The selected payment, beside the list on a wide screen. With none chosen
    /// (or the chosen one deleted), the newest in the list.
    @ViewBuilder
    private func detailPane(_ sections: [DaySection]) -> some View {
        let visible = sections.flatMap(\.expenses)
        if let expense = selected.flatMap({ chosen in visible.first { $0.persistentModelID == chosen.persistentModelID } }) ?? visible.first {
            NavigationStack {
                ExpenseDetailView(expense: expense)
            }
            .id(expense.persistentModelID)
        } else {
            ContentUnavailableView("No payment selected", systemImage: "list.bullet.rectangle",
                                   description: Text("Choose a payment on the left to see it here."))
        }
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
            if !model.isSearching {
                monthSummary
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: Theme.Spacing.s, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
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

    @ViewBuilder
    private func link(_ expense: Expense) -> some View {
        if isWide {
            // Side by side: a tap shows the payment on the right instead of opening it.
            let isSelected = expense.persistentModelID == (selected ?? model.sections(from: expenses).first?.expenses.first)?.persistentModelID
            Button {
                selected = expense
            } label: {
                ExpenseRow(expense: expense)
                    .padding(.vertical, 2)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .listRowBackground(isSelected ? Color.accentColor.opacity(0.14) : Color.kiraSurface)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            NavigationLink(value: expense) {
                ExpenseRow(expense: expense)
                    .padding(.vertical, 2)
            }
            .matchedTransitionSource(id: expense.persistentModelID, in: zoom)
        }
    }

    private func row(_ expense: Expense) -> some View {
        link(expense)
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

    // MARK: Month

    /// ‹ December 2026 ▾ › and what went out and came in that month.
    private var monthSummary: some View {
        let calendar = Calendar.current
        let month = model.month ?? .now
        let months = TransactionsViewModel.months(in: expenses)
        let canGoBack = months.last.map { calendar.compare($0, to: month, toGranularity: .month) == .orderedAscending } ?? false
        let canGoForward = calendar.compare(month, to: .now, toGranularity: .month) == .orderedAscending
        let totals = model.totals(from: expenses)
        return VStack(spacing: Theme.Spacing.m) {
            HStack {
                monthStep("Previous month", systemImage: "chevron.left", enabled: canGoBack) { model.stepMonth(by: -1) }
                Spacer()
                Menu {
                    Picker("Month", selection: Binding(
                        get: { calendar.dateInterval(of: .month, for: month)?.start ?? month },
                        set: { newMonth in withAnimation(Theme.Motion.spring) { model.month = newMonth } }
                    )) {
                        ForEach(months, id: \.self) { start in
                            Text(start.formatted(.dateTime.month(.wide).year())).tag(start)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(month.formatted(.dateTime.month(.wide).year()))
                            .contentTransition(.numericText())
                        Image(systemName: "chevron.down").font(.caption.weight(.bold))
                    }
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.vertical, 10)
                    .background(Color.kiraSurface, in: .capsule)
                }
                .tint(.primary)
                .accessibilityLabel("Month: \(month.formatted(.dateTime.month(.wide).year()))")
                Spacer()
                monthStep("Next month", systemImage: "chevron.right", enabled: canGoForward) { model.stepMonth(by: 1) }
            }
            HStack(spacing: 0) {
                total("Spent", totals.spent, symbol: "arrow.up.right", color: .red)
                Divider().frame(height: 36)
                total("Received", totals.received, symbol: "arrow.down.left", color: .green)
                    .padding(.leading, Theme.Spacing.l)
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
            .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .padding(.top, Theme.Spacing.s)
        .sensoryFeedback(.selection, trigger: model.month)
    }

    private func monthStep(_ label: String, systemImage: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Theme.Motion.spring, action)
        } label: {
            Image(systemName: systemImage)
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(Color.kiraSurface, in: .circle)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private func total(_ title: String, _ amount: Decimal, symbol: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.s) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(color)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Money.format(amount))
                    .font(.amount(.title3))
                    .foregroundStyle(color)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
