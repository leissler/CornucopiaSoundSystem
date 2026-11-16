import PaulincheCore
import PaulincheEngine
import SwiftUI

/// The hybrid patch as the ear meets it: PCM attack region, crossfade handoff,
/// then the wavetable frame bank — one strip, one playhead. The segmented
/// `AuditionPlayhead` maps 1:1 onto the two segments; the body playhead is the
/// bank position (which frame is cycling), so sweeps and scans become visible
/// instead of aliasing into jitter.
struct HybridWaveformTimelineView: View {
    var attackSummary: WaveformSummary
    var bodySummary: WaveformSummary
    /// Layout share of the attack segment, 0…1 of the full width.
    var attackFraction: CGFloat
    /// Crossfade share of the attack segment (shaded handoff tail).
    var crossfadeFraction: CGFloat
    var playhead: AuditionPlayhead?
    /// Bank playheads are meaningless for a single-frame bank (intra-cycle
    /// phase at UI rate); callers hide them there.
    var showsBodyPlayhead: Bool = true
    var cornerRadius: CGFloat = Design.Radius.section
    var centerLineOpacity: Double = 0.3

    private static let attackTint = Design.Accent.trim

    var body: some View {
        GeometryReader { proxy in
            let attackWidth = (proxy.size.width * attackFraction).rounded()

            HStack(spacing: 0) {
                SampleWaveformView(summary: attackSummary, cornerRadius: 0, centerLineOpacity: centerLineOpacity)
                    .overlay(Self.attackTint.opacity(0.07))
                    .frame(width: attackWidth)
                SampleWaveformView(summary: bodySummary, cornerRadius: 0, centerLineOpacity: centerLineOpacity)
            }
            .overlay(alignment: .leading) {
                crossfadeShade(attackWidth: attackWidth)
            }
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Self.attackTint.opacity(0.55))
                    .frame(width: 1)
                    .offset(x: attackWidth - 0.5)
            }
            .overlay {
                if let fraction = playheadFraction {
                    WaveformPlayheadOverlay(progress: fraction)
                }
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        }
        .accessibilityLabel("Hybrid timeline: PCM attack, then wavetable bank")
    }

    private func crossfadeShade(attackWidth: CGFloat) -> some View {
        let width = max(0, min(1, crossfadeFraction)) * attackWidth
        return LinearGradient(
            colors: [Self.attackTint.opacity(0), Self.attackTint.opacity(0.22)],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: width)
        .offset(x: attackWidth - width)
        .allowsHitTesting(false)
    }

    /// Segment progress mapped onto the full strip width.
    private var playheadFraction: Double? {
        guard let playhead else { return nil }
        switch playhead.segment {
            case .attack:
                return playhead.progress * attackFraction
            case .body:
                guard showsBodyPlayhead else { return nil }
                return attackFraction + (playhead.progress * (1 - attackFraction))
        }
    }
}
