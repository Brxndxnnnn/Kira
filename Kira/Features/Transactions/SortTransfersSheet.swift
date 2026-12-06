import SwiftData
import SwiftUI

/// Asks what each transfer out was for, one at a time. A PayNow or PayLah! payment
/// goes to a person, so Kira can't tell from the name whether it was dinner,
/// groceries or rent.
struct SortTransfersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A transfer still missing its amount is asked about once the amount is in.
    @Query(filter: #Predicate<Expense> { $0.needsCategory && $0.statusRaw != "needsReview" }, sort: \Expense.date)
    private var unsorted: [Expense]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var pickCount = 0

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: Theme.Spacing.m)]

    var body: some View {
        NavigationStack {
            Group {
                if let transfer = unsorted.first {
                    ScrollView {
                        VStack(spacing: Theme.Spacing.xl) {
                            header(transfer)
                            LazyVGrid(columns: columns, spacing: Theme.Spacing.m) {
                                ForEach(categories) { category in
                                    cell(category) {
                                        pickCount += 1
                                        ExpenseEditor.setCategory(category, for: transfer, in: context)
                                    }
                                }
                            }
                            Button("Leave Uncategorised") {
                                ExpenseEditor.dismissCategoryQuestion(for: transfer, in: context)
                            }
                            .font(.subheadline.weight(.medium))
                        }
                        .padding(Theme.Spacing.l)
                        .id(transfer.persistentModelID)
                        .transition(.push(from: .trailing))
                    }
                } else {
                    EmptyStateView(symbol: "checkmark.circle", title: "All sorted", message: "Every transfer has a category.")
                }
            }
            .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion), value: unsorted.first?.persistentModelID)
            .background(Color.kiraBackground)
            .navigationTitle(unsorted.count > 1 ? "What were these for? (\(unsorted.count))" : "What was this for?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(unsorted.isEmpty ? "Done" : "Later") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: pickCount)
        .onChange(of: unsorted.isEmpty) { _, isEmpty in
            if isEmpty { dismiss() }
        }
    }

    private func header(_ transfer: Expense) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            CategoryIcon(symbol: transfer.source.symbol, color: .accentColor, size: 64)
            Text("\(transfer.formattedAmount) to \(transfer.displayMerchant)")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("\(transfer.source.label) · \(transfer.date.formatted(date: .abbreviated, time: .shortened))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func cell(_ category: Category, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.s) {
                CategoryIcon(category: category, size: 44)
                Text(category.name)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.m)
            .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}

#if DEBUG
#Preview {
    Text("Home").sheet(isPresented: .constant(true)) { SortTransfersSheet() }
        .modelContainer(SampleData.previewContainer)
}
#endif
