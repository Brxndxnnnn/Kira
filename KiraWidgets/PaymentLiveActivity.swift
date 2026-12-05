import ActivityKit
import SwiftUI
import WidgetKit

/// The Live Activity for a captured payment: Kira's own card on the Lock Screen,
/// and compact and expanded views in the Dynamic Island.
struct PaymentLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PaymentActivityAttributes.self) { context in
            PaymentCardView(payment: context.state)
                .padding(16)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            let payment = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PaymentGlyph(payment: payment, size: 40)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(payment.amount)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        Text(payment.needsReview && payment.merchant.isEmpty ? "Needs review" : payment.merchant)
                            .font(.headline)
                            .lineLimit(1)
                        Text(payment.needsReview ? "Open Kira to check" : payment.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Label("Logged in Kira", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color.kiraAccent)
                        Spacer()
                        Text("This month \(payment.monthTotal)")
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: payment.needsReview ? "exclamationmark.circle.fill" : payment.symbol)
                    .foregroundStyle(payment.needsReview ? Color.orange : Color(hex: payment.colorHex))
            } compactTrailing: {
                Text(payment.amount.isEmpty ? "Review" : payment.amount)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .lineLimit(1)
            } minimal: {
                Image(systemName: payment.needsReview ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(payment.needsReview ? Color.orange : Color.kiraAccent)
            }
            .keylineTint(Color.kiraAccent)
        }
    }
}
