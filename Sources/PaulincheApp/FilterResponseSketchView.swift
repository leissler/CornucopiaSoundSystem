import PaulincheCore
import SwiftUI

/// A tiny read-only frequency-response sketch for the filter bank: the solid
/// trace is the response at the first bank frame (cutoff start), the faint one
/// at the last frame (cutoff end), so the sweep direction is visible at a
/// glance. The resonance bump rides on both.
struct FilterResponseSketchView: View {
    var type: WavetableFilterBank.FilterType
    var cutoffStart: Double
    var cutoffEnd: Double
    var poleCount: Int
    var resonance: Double
    var notchCount: Int = 1
    var frameSize: Int = 64

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 2

            func responsePath(cutoff: Double) -> Path {
                var path = Path()
                let steps = 48
                for step in 0...steps {
                    let x = Double(step) / Double(steps)
                    let y = min(
                        1,
                        Self.response(
                            at: x,
                            cutoff: cutoff,
                            type: type,
                            poleCount: poleCount,
                            resonance: resonance,
                            notchCount: notchCount,
                            frameSize: frameSize
                        )
                    )
                    let point = CGPoint(
                        x: inset + x * (size.width - inset * 2),
                        y: inset + (1 - y) * (size.height - inset * 2)
                    )
                    if step == 0 {
                        path.move(to: point)
                    } else {
                        path.addLine(to: point)
                    }
                }
                return path
            }

            context.stroke(
                responsePath(cutoff: cutoffEnd),
                with: .color(Design.Waveform.trace.opacity(0.3)),
                style: StrokeStyle(lineWidth: 1.2, lineJoin: .round)
            )
            context.stroke(
                responsePath(cutoff: cutoffStart),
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

    /// Cheap display-only response model — pass level plus a resonance bump at
    /// the cutoff; nothing here feeds the DSP.
    nonisolated private static func response(
        at x: Double,
        cutoff: Double,
        type: WavetableFilterBank.FilterType,
        poleCount: Int,
        resonance: Double,
        notchCount: Int,
        frameSize: Int
    ) -> Double {
        let level = 0.68
        let safePoles = Double(min(4, max(1, poleCount)))
        let rolloffWidth = 0.38 / safePoles
        let selfOscillation = max(0, (resonance - 0.9) / 0.1)
        let bumpWidth = 0.06 - (selfOscillation * 0.035)
        let bump = type == .notch
            ? 0
            : (resonance * 0.5 + selfOscillation * 0.65) * exp(-pow((x - cutoff) / bumpWidth, 2))

        let base: Double
        switch type {
            case .lowpass:
                base = x <= cutoff ? level : max(0, level * (1 - (x - cutoff) / rolloffWidth))
            case .highpass:
                base = x >= cutoff ? level : max(0, level * (1 - (cutoff - x) / rolloffWidth))
            case .bandpass:
                let width = (0.07 + (1 - resonance) * 0.1) / sqrt(safePoles / 2)
                base = level * exp(-pow((x - cutoff) / width, 2))
            case .notch:
                // The axis is the cutoff's own exponential harmonic mapping,
                // so the comb's integer multiples are *additive* offsets here,
                // not multiples of the cutoff — and constant Q means every
                // notch keeps the same width on this axis.
                let filter = WavetableFilterBank(type: .notch, resonance: resonance)
                let harmonicSpan = log(Double(max(2, frameSize / 2)))
                let width = max(0.008, (1 / filter.effectiveQ) / harmonicSpan) * (0.6 + 0.4 * safePoles / 2)
                var value = level
                for step in 1...max(1, notchCount) {
                    let center = cutoff + (log(Double(step)) / harmonicSpan)
                    guard center <= 1.05 else { break }
                    value *= 1 - exp(-pow((x - center) / width, 2))
                }
                base = value
        }
        return base + bump
    }
}
