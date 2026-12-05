import SwiftUI

/// The designed "payment logged" card: category icon, merchant, amount, and
/// this month's running total. Used on the Lock Screen by the Live Activity and
/// inside the expanded notification.
struct PaymentCardView: View {
    let payment: PaymentSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PaymentGlyph(payment: payment, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(payment.needsReview && payment.merchant.isEmpty ? "Payment needs review" : payment.merchant)
                        .font(.headline)
                        .lineLimit(1)
                    Text(payment.needsReview ? "Open Kira to check the details" : payment.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if !payment.amount.isEmpty {
                    Text(payment.amount)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            HStack {
                Label("Kira", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.kiraAccent)
                Spacer()
                Text("This month \(payment.monthTotal)")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote.weight(.medium))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Category symbol on a tinted rounded square.
struct PaymentGlyph: View {
    let payment: PaymentSummary
    var size: CGFloat = 44

    var body: some View {
        let color = payment.needsReview ? Color.orange : Color(hex: payment.colorHex)
        Image(systemName: payment.needsReview ? "exclamationmark" : payment.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.18), in: .rect(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}
