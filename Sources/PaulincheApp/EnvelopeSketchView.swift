import SwiftUI

/// A tiny read-only envelope sketch drawn above a card's sliders: a polyline
/// through normalized points (x 0…1 left→right, y 0…1 bottom→top). Bipolar
/// envelopes (pitch) show a dashed center line instead of the area fill.
struct EnvelopeSketchView: View {
    var points: [CGPoint]
    var showsCenterLine = false

    var body: some View {
        Canvas { context, size in
            guard points.count >= 2 else { return }
            let inset: CGFloat = 2

            func map(_ point: CGPoint) -> CGPoint {
                CGPoint(
                    x: inset + point.x * (size.width - inset * 2),
                    y: inset + (1 - point.y) * (size.height - inset * 2)
                )
            }

            if showsCenterLine {
                var center = Path()
                center.move(to: CGPoint(x: 0, y: size.height / 2))
                center.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(
                    center,
                    with: .color(.secondary.opacity(0.3)),
                    style: StrokeStyle(lineWidth: 1, dash: [2, 3])
                )
            }

            var line = Path()
            line.move(to: map(points[0]))
            for point in points.dropFirst() {
                line.addLine(to: map(point))
            }

            if !showsCenterLine {
                var fill = line
                fill.addLine(to: CGPoint(x: map(points[points.count - 1]).x, y: size.height - inset))
                fill.addLine(to: CGPoint(x: map(points[0]).x, y: size.height - inset))
                fill.closeSubpath()
                context.fill(fill, with: .color(Design.Waveform.trace.opacity(0.12)))
            }

            context.stroke(
                line,
                with: .color(Design.Waveform.trace.opacity(0.85)),
                style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)
            )
        }
        .frame(height: 28)
        .frame(maxWidth: .infinity)
        .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: Design.Radius.tile))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
