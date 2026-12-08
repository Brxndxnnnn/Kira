import SwiftUI

/// A day's spending as a segmented ring: the arc's length is the spend against
/// the denominator, and each category takes its share of that arc, largest
/// first, clockwise from 12 o'clock.
///
/// Over the denominator the ring completes and a thinner outer arc shows the
/// overflow (up to one more turn; beyond that the number says it). Without a
/// denominator the ring sits at 40% in grey. Pure drawing: no data access.
struct SpendRing: View {
    let segments: [RingSegment]
    /// Spend ÷ denominator; above 1 when over. Ignored when `hasDenominator` is false.
    let fill: Double
    var hasDenominator = true
    var lineWidth: CGFloat = 4
    /// Space between segments, in points along the ring.
    var gap: CGFloat = 1.75

    var body: some View {
        Canvas { context, size in
            let overflowWidth = max(lineWidth * 0.5, 1.5)
            let inset = lineWidth / 2 + (fill > 1 ? overflowWidth + 1 : 0)
            let radius = min(size.width, size.height) / 2 - inset
            guard radius > 0 else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            func arc(from start: Double, to end: Double, radius: CGFloat) -> Path {
                var path = Path()
                path.addArc(center: center, radius: radius,
                            startAngle: .degrees(start * 360 - 90), endAngle: .degrees(end * 360 - 90), clockwise: false)
                return path
            }

            // Track.
            context.stroke(arc(from: 0, to: 1, radius: radius), with: .color(Color.kiraFill),
                           style: StrokeStyle(lineWidth: lineWidth))

            guard !segments.isEmpty else { return }
            guard hasDenominator else {
                context.stroke(arc(from: 0, to: 0.4, radius: radius), with: .color(Color(.systemGray3)),
                               style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                return
            }

            let length = min(max(fill, 0), 1)
            let gapFraction = segments.count > 1 ? Double(gap / (2 * .pi * radius)) : 0
            var start = 0.0
            for segment in segments {
                let span = segment.fraction.doubleValue * length
                let end = start + span
                let drawnEnd = max(start, end - gapFraction)
                if drawnEnd > start {
                    context.stroke(arc(from: start, to: drawnEnd, radius: radius), with: .color(segment.color),
                                   style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                }
                start = end
            }

            if fill > 1 {
                let overflow = min(fill - 1, 1)
                context.stroke(arc(from: 0, to: overflow, radius: radius + lineWidth / 2 + overflowWidth / 2 + 1),
                               // Grey, not white (today's outline is white) and not red
                               // (spending more isn't a mistake).
                               with: .color(Color(.systemGray)),
                               style: StrokeStyle(lineWidth: overflowWidth, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Rings") {
    let food = RingSegment(id: "f", name: "Food", amount: 30, fraction: 0.6, colorHex: Palette.orange, isOther: false)
    let transport = RingSegment(id: "t", name: "Transport", amount: 15, fraction: 0.3, colorHex: Palette.blue, isOther: false)
    let other = RingSegment(id: "o", name: "Other", amount: 5, fraction: 0.1, colorHex: nil, isOther: true)
    return HStack(spacing: 16) {
        ForEach([0.0, 0.45, 0.99, 1.0, 1.6], id: \.self) { fill in
            SpendRing(segments: [food, transport, other], fill: fill)
                .frame(width: 40, height: 40)
        }
        SpendRing(segments: [food], fill: 0.5, hasDenominator: false)
            .frame(width: 40, height: 40)
    }
    .padding()
}
