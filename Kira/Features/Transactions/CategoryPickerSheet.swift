import SwiftData
import SwiftUI

/// Grid of categories. Used to recategorize from a swipe, from detail and in the editor.
struct CategoryPickerSheet: View {
    let selected: Category?
    let onSelect: (Category?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var pickCount = 0

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: Theme.Spacing.m)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: Theme.Spacing.m) {
                    ForEach(categories) { category in
                        cell(name: category.name, category: category)
                    }
                    cell(name: "None", category: nil)
                }
                .padding(Theme.Spacing.l)
            }
            .background(Color.kiraBackground)
            .navigationTitle("Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: pickCount)
    }

    private func cell(name: String, category: Category?) -> some View {
        let isSelected = category?.persistentModelID == selected?.persistentModelID
        return Button {
            pickCount += 1
            onSelect(category)
            dismiss()
        } label: {
            VStack(spacing: Theme.Spacing.s) {
                CategoryIcon(category: category, size: 46)
                Text(name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.m)
            .padding(.horizontal, Theme.Spacing.xs)
            .background(Color.kiraSurface, in: .rect(cornerRadius: Theme.Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(category.displayColor, lineWidth: isSelected ? 2 : 0)
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    Color.kiraBackground
        .sheet(isPresented: .constant(true)) {
            CategoryPickerSheet(selected: nil) { _ in }
        }
        .modelContainer(SampleData.previewContainer)
}
#endif
