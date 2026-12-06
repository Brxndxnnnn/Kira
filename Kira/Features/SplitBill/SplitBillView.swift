import SwiftData
import SwiftUI

/// The editable bill: fix what the scan got wrong, say who had what, and see
/// what each person owes.
struct SplitBillView: View {
    @Bindable var bill: SplitBill

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var editingItem: SplitBillItem?
    @State private var isAddingItem = false
    @State private var isEditingTotals = false
    @State private var isAddingPerson = false
    @State private var newPersonName = ""
    @State private var isConfirmingDelete = false
    @State private var isPickingCurrency = false

    private var currency: String { bill.currencyCode }
    private var codes: [ReceiptWarning.Code] { bill.warningCodes.compactMap(ReceiptWarning.Code.init(rawValue:)) }
    private var allocation: SplitAllocator.Allocation<PersistentIdentifier>? { SplitBillEditor.allocation(for: bill) }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.xl) {
                header
                if bill.isFinished {
                    doneCard
                } else if !codes.isEmpty {
                    warningsCard
                }
                Group {
                    peopleSection
                    itemsSection
                    totalsSection
                }
                // A finished split is a record: reopen it to change anything.
                .disabled(bill.isFinished)
                sharesSection
                if !bill.isFinished { finishSection }

                Button("Delete Split", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                    .font(.body.weight(.medium))
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.bottom, Theme.Spacing.xxl)
        }
        .background(Color.kiraBackground)
        .navigationTitle("Split Bill")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAddingItem) {
            SplitItemEditorSheet(currency: currency) { name, qty, unitPrice, total in
                SplitBillEditor.addItem(to: bill, name: name, qty: qty, unitPrice: unitPrice, total: total, in: context)
            }
        }
        .sheet(item: $editingItem) { item in
            SplitItemEditorSheet(currency: currency, item: item) { name, qty, unitPrice, total in
                SplitBillEditor.updateItem(item, name: name, qty: qty, unitPrice: unitPrice, total: total, in: context)
            }
        }
        .sheet(isPresented: $isPickingCurrency) {
            CurrencyPickerSheet(selected: currency) { code in
                SplitBillEditor.setCurrency(code, for: bill, in: context)
            }
        }
        .sheet(isPresented: $isEditingTotals) {
            SplitTotalsEditorSheet(bill: bill)
        }
        .alert("Add a person", isPresented: $isAddingPerson) {
            TextField("Name", text: $newPersonName)
            Button("Add") {
                SplitBillEditor.addParticipant(named: newPersonName, to: bill, in: context)
                newPersonName = ""
            }
            Button("Cancel", role: .cancel) { newPersonName = "" }
        }
        .confirmationDialog("Delete this split?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                SplitBillEditor.delete(bill, in: context)
            }
        } message: {
            Text("The payment stays; only the split is removed.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: Theme.Spacing.s) {
            Text(verbatim: bill.merchant.isEmpty ? "Receipt" : bill.merchant)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(Money.format(bill.total ?? 0, currency: currency))
                .font(.heroAmount(size: 40))
                .monospacedDigit()
            Button { isPickingCurrency = true } label: {
                HStack(spacing: 4) {
                    Text(SplitTotalsEditorSheet.currencyName(currency))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .font(.footnote.weight(.medium))
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, 6)
                .background(Color.kiraFill, in: .capsule)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Currency, \(SplitTotalsEditorSheet.currencyName(currency))")
            .accessibilityHint("Changes the currency if it was read wrongly")
            .disabled(bill.isFinished)
            statusBadge
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.l)
    }

    @ViewBuilder private var statusBadge: some View {
        if bill.isFinished {
            Label("Split done", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.green)
        } else if bill.status == .ready {
            Label("Checked", systemImage: "checkmark.seal.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.green)
        } else {
            Label("Needs review", systemImage: "exclamationmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
        }
    }

    // MARK: - Finishing

    private var doneCard: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: bill.finishedAt)
                .accessibilityHidden(true)
            Text("Split done")
                .font(.headline)
            if let original = bill.originalPaidAmount, let share = bill.expense?.amount {
                Text("The payment now counts only your share: \(Money.format(share, currency: currency)) of the \(Money.format(original, currency: currency)) you paid.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button("Edit Split", systemImage: "pencil") {
                SplitBillEditor.reopen(bill, in: context)
            }
            .buttonStyle(.bordered)
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: .infinity)
        .background(.green.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var finishSection: some View {
        let problem = SplitBillEditor.finishProblem(bill)
        return VStack(spacing: Theme.Spacing.s) {
            Button("Finish Split", systemImage: "checkmark.circle") {
                withAnimation(Theme.Motion.spring) {
                    _ = SplitBillEditor.finish(bill, in: context)
                }
            }
            .buttonStyle(KiraProminentButtonStyle())
            .disabled(problem != nil)
            .sensoryFeedback(.success, trigger: bill.finishedAt)
            Text(problem ?? "Finishing confirms the figures and changes this payment to your share, so your spending only counts what you owe.")
                .font(.footnote)
                .foregroundStyle(problem == nil ? .secondary : Color.orange)
                .multilineTextAlignment(.center)
        }
    }

    private var warningsCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            ForEach(codes, id: \.self) { code in
                Label(code.message, systemImage: code.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(code.isError ? .red : .primary)
            }
            if bill.status == .needsReview {
                if SplitBillEditor.hasBlockingErrors(bill) {
                    Text("Fix the items or totals before the split can be confirmed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Check the items and totals against the receipt. If they're right, confirm them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Figures Look Right", systemImage: "checkmark") {
                        SplitBillEditor.confirm(bill, in: context)
                    }
                    .buttonStyle(KiraProminentButtonStyle())
                }
            }
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    // MARK: - People

    private var peopleSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            SectionHeader(title: "People") {
                Button("Add", systemImage: "person.badge.plus") { isAddingPerson = true }
                    .font(.subheadline.weight(.medium))
            }
            FlowLayout(spacing: Theme.Spacing.s) {
                ForEach(bill.sortedParticipants) { person in
                    Chip(title: person.name, symbol: person.isCreator ? "person.fill" : "person", isSelected: false)
                        .contextMenu {
                            Button("Give Them Everything", systemImage: "arrow.down.to.line") {
                                SplitBillEditor.assignEverything(to: person, in: bill, context: context)
                            }
                            if !person.isCreator {
                                Button("Remove", systemImage: "trash", role: .destructive) {
                                    SplitBillEditor.removeParticipant(person, in: context)
                                }
                            }
                        }
                }
            }
            if bill.participants.count < 2 {
                Text("Add the people you're splitting with, then tap their names under each item.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Items

    private var itemsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            SectionHeader(title: itemsTitle) {
                Menu {
                    Button("Add Item", systemImage: "plus") { isAddingItem = true }
                    Button("Split Everything Evenly", systemImage: "equal.circle") {
                        SplitBillEditor.splitEvenly(bill, in: context)
                    }
                    Button("Clear Who Had What", systemImage: "xmark.circle") {
                        SplitBillEditor.clearAssignments(bill, in: context)
                    }
                } label: {
                    Label("Options", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                }
                .accessibilityLabel("Item options")
            }

            if unassignedItemCount > 0 {
                Label(
                    unassignedItemCount == 1
                        ? "1 item hasn't been given to anyone yet. Tap who had it."
                        : "\(unassignedItemCount) items haven't been given to anyone yet. Tap who had each one.",
                    systemImage: "exclamationmark.circle.fill"
                )
                .font(.footnote.weight(.medium))
                .foregroundStyle(.orange)
            }

            if bill.items.isEmpty {
                KiraCard {
                    VStack(spacing: Theme.Spacing.m) {
                        Text("No items yet")
                            .font(.headline)
                        Button("Add Item", systemImage: "plus") { isAddingItem = true }
                            .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(Array(bill.sortedItems.enumerated()), id: \.element.id) { index, item in
                    itemCard(item, number: index + 1)
                }
                Button("Add Item", systemImage: "plus") { isAddingItem = true }
                    .font(.subheadline.weight(.medium))
            }
        }
    }

    private var unassignedItemCount: Int { bill.items.filter(\.assignees.isEmpty).count }

    /// "Items · 5", plus the piece count when some lines have a quantity,
    /// so the list can be tallied against the receipt.
    private var itemsTitle: String {
        let lines = bill.items.count
        guard lines > 0 else { return "Items" }
        let pieces = bill.items.reduce(0) { $0 + $1.qty }
        return pieces == lines ? "Items · \(lines)" : "Items · \(lines) (\(pieces) pcs)"
    }

    private func itemCard(_ item: SplitBillItem, number: Int) -> some View {
        KiraCard {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Button { editingItem = item } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(number)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 22, alignment: .leading)
                            .accessibilityLabel("Item \(number)")
                        if item.qty > 1 {
                            Text("\(item.qty)×").foregroundStyle(.secondary)
                        }
                        Text(verbatim: item.name)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: Theme.Spacing.m)
                        Text(Money.format(item.total, currency: currency))
                            .monospacedDigit()
                            .foregroundStyle(item.total < 0 ? .red : .primary)
                    }
                    .font(.body)
                    .foregroundStyle(.primary)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Edits this item")
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { editingItem = item }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        SplitBillEditor.deleteItem(item, in: context)
                    }
                }

                FlowLayout(spacing: Theme.Spacing.xs) {
                    ForEach(bill.sortedParticipants) { person in
                        let isOn = item.assignees.contains(person)
                        Button {
                            SplitBillEditor.toggle(person, on: item, in: context)
                        } label: {
                            Chip(title: person.name, isSelected: isOn)
                                .font(.footnote)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("\(person.name) had \(item.name)")
                        .accessibilityValue(isOn ? "Yes" : "No")
                    }
                }
                if item.assignees.isEmpty {
                    Text("Not assigned. Tap who had this.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                } else if item.assignees.count > 1 {
                    Text("Shared by \(item.assignees.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if item.assignees.isEmpty {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(.orange.opacity(0.7), lineWidth: 1.5)
            }
        }
    }

    // MARK: - Totals

    private var totalsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            SectionHeader(title: "Totals") {
                Button("Edit") { isEditingTotals = true }
                    .font(.subheadline.weight(.medium))
            }
            KiraCard {
                VStack(spacing: Theme.Spacing.m) {
                    amountRow("Subtotal", bill.subtotal)
                    ForEach(bill.sortedCharges) { charge in
                        amountRow(chargeLabel(charge), charge.amount, verbatim: true)
                    }
                    Divider()
                    amountRow("Total", bill.total, bold: true)
                }
            }
        }
    }

    private func chargeLabel(_ charge: SplitBillCharge) -> String {
        guard let rate = charge.rate else { return charge.label }
        let percent = (rate * 100).formatted(.number.precision(.fractionLength(0...2)))
        return charge.label.contains("%") ? charge.label : "\(charge.label) (\(percent)%)"
    }

    private func amountRow(_ label: String, _ amount: Decimal?, bold: Bool = false, verbatim: Bool = false) -> some View {
        HStack {
            if verbatim { Text(verbatim: label) } else { Text(label) }
            Spacer()
            Text(amount.map { Money.format($0, currency: currency) } ?? "Not printed")
                .monospacedDigit()
                .foregroundStyle(amount == nil ? .secondary : .primary)
        }
        .font(bold ? .body.weight(.semibold) : .body)
    }

    // MARK: - Shares

    @ViewBuilder private var sharesSection: some View {
        if let allocation {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                SectionHeader("Who owes what")
                KiraCard {
                    VStack(spacing: Theme.Spacing.m) {
                        ForEach(bill.sortedParticipants) { person in
                            HStack {
                                Text(verbatim: person.name)
                                if person.isCreator {
                                    Text("paid").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Money.format(allocation.shares[person.persistentModelID] ?? 0, currency: currency))
                                    .font(.body.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                        if allocation.unassigned != 0 {
                            Divider()
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Label("Not assigned", systemImage: "exclamationmark.circle.fill")
                                    Spacer()
                                    Text(Money.format(allocation.unassigned, currency: currency))
                                        .font(.body.weight(.semibold))
                                        .monospacedDigit()
                                }
                                Text(unassignedItemCount > 0
                                     ? "Nobody pays this yet. Tap who had each orange item above."
                                     : "The items don't add up to the bill, so nobody pays this yet. Add the missing item or fix the totals.")
                                    .font(.caption)
                            }
                            .foregroundStyle(.orange)
                        }
                    }
                }
                Text(sharesFootnote(allocation))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sharesFootnote(_ allocation: SplitAllocator.Allocation<PersistentIdentifier>) -> String {
        var parts: [String] = []
        if allocation.usedFallbackRatio {
            parts.append("There's no subtotal, so charges aren't shared out.")
        } else if allocation.ratio != 1 {
            let ratio = allocation.ratio.formatted(.number.precision(.fractionLength(0...3)))
            parts.append("Charges are shared in proportion: each person pays ×\(ratio) of their items.")
        }
        parts.append("A cent left over from rounding goes to whoever paid; anything more stays unassigned.")
        if bill.status != .ready { parts.append("These figures aren't confirmed yet.") }
        return parts.joined(separator: " ")
    }
}

/// Lays children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
