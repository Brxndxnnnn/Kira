import SwiftData
import SwiftUI

/// "Deleted Jumbo Seafood · $60.00 — Undo", for a few seconds after any delete,
/// as Mail and Photos do. A swipe deletes at once; Undo puts the payment back
/// as it was, split and paid-back links included.
struct UndoDeleteBar: ViewModifier {
    /// How long Undo is offered.
    static let duration: Duration = .seconds(5)

    /// Optional so a preview without one still renders; there's nothing to undo then.
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Clear of the tab bar on the tab screens; nothing to clear in a sheet.
    var bottomPadding: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let deleted = router?.recentlyDeleted {
                    bar(deleted)
                        .padding(.horizontal, Theme.Spacing.l)
                        .padding(.bottom, bottomPadding)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: deleted.id) {
                            try? await Task.sleep(for: Self.duration)
                            guard router?.recentlyDeleted?.id == deleted.id else { return }
                            withAnimation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion)) {
                                router?.recentlyDeleted = nil
                            }
                        }
                }
            }
            .animation(Theme.Motion.resolve(Theme.Motion.spring, reduceMotion: reduceMotion),
                       value: router?.recentlyDeleted?.id)
    }

    private func bar(_ deleted: DeletedExpense) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "trash.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Deleted \(deleted.summary)")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            Button("Undo") {
                deleted.restore(in: context)
                router?.recentlyDeleted = nil
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .accessibilityHint("Puts the payment back")
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.m)
        .background(.regularMaterial, in: .capsule)
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    func undoDeleteBar(bottomPadding: CGFloat = Theme.Spacing.l) -> some View {
        modifier(UndoDeleteBar(bottomPadding: bottomPadding))
    }
}
