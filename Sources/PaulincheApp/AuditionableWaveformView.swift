import PaulincheCore
import SwiftUI

/// The shared "waveform + one-shot / looped audition knobs" element. Used by the
/// instruments pane row and the mix sheet so the audition control and playhead live in
/// one place. The caller supplies already-computed values (summary, loop, preview state)
/// and the `preview(looped:)` action; the looped knob disables itself when unsupported.
struct AuditionableWaveformView: View {
    @Environment(\.colorScheme) private var colorScheme

    /// A11y / help label subject (usually the instrument name).
    var name: String
    var title: String?
    var subtitle: String?
    var summary: WaveformSummary
    var loop: SampleLoop?
    var waveformHeight: CGFloat = 26
    var cornerRadius: CGFloat = 5
    var centerLineOpacity: Double = 0.28
    var playheadProgress: Double?
    var isSelected: Bool = false
    var isPreviewing: Bool
    var isPreviewingLooped: Bool
    var supportsOneShot: Bool
    var supportsLooped: Bool
    var preview: (_ looped: Bool) -> Void
    /// Raw frames, only needed when `beacons` is set (for zero-crossing snapping).
    var frames: [Float] = []
    /// Optional editable region/loop handles overlaid on the waveform. Most consumers
    /// leave this nil; the instrument editor supplies it.
    var beacons: Beacons?
    /// Replaces the default waveform strip (e.g. the hybrid timeline in the
    /// wavetable editor header). The content draws its own playhead;
    /// `playheadProgress`, `loop`, and `beacons` are ignored when set.
    var waveformContent: (() -> AnyView)?

    /// Editable state and commit callbacks for the beacon overlay. `end` uses
    /// frameCount as the "not set" sentinel so drag math stays uniform; the
    /// model collapses values at the natural end back to nil on commit.
    struct Beacons {
        var startOffset: Binding<Int>
        var end: Binding<Int>
        var loopStart: Binding<Int>
        var loopEnd: Binding<Int>
        var loopEnabled: Binding<Bool>
        /// The model-backed values used for drawing. The bindings remain local
        /// drag state so a handle can move before SwiftUI's next body pass.
        var displayedStartOffset: Int
        var displayedEnd: Int
        var displayedLoopStart: Int
        var displayedLoopEnd: Int
        var displayedLoopEnabled: Bool
        var snapLoopDragToZeroCrossings: Bool
        var changedStartOffset: () -> Void
        var changedEnd: () -> Void
        var changedLoop: () -> Void
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if title != nil || subtitle != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        if let title {
                            Text(title)
                                .foregroundStyle(isSelected ? Design.Selection.primaryText(colorScheme: colorScheme) : .primary)
                                .lineLimit(1)
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption2)
                                .foregroundStyle(isSelected ? Design.Selection.secondaryText(colorScheme: colorScheme) : .secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 5) {
                    InstrumentPreviewButton(
                        systemImage: isPreviewing && !isPreviewingLooped ? "stop.fill" : "play.fill",
                        isSelected: isSelected,
                        isActive: isPreviewing && !isPreviewingLooped,
                        isEnabled: supportsOneShot,
                        help: supportsOneShot ? (isPreviewing && !isPreviewingLooped ? "Stop preview" : "Preview one-shot") : "Preview unavailable",
                        accessibilityLabel: supportsOneShot ? (isPreviewing && !isPreviewingLooped ? "Stop preview for \(name)" : "Preview \(name)") : "Preview unavailable for \(name)",
                        action: { preview(false) }
                    )
                    InstrumentPreviewButton(
                        systemImage: isPreviewingLooped ? "stop.fill" : "repeat",
                        isSelected: isSelected,
                        isActive: isPreviewingLooped,
                        isEnabled: supportsLooped,
                        help: supportsLooped ? (isPreviewingLooped ? "Stop looped preview" : "Preview looped") : "No loop",
                        accessibilityLabel: supportsLooped ? (isPreviewingLooped ? "Stop looped preview for \(name)" : "Preview \(name) looped") : "Looped preview unavailable for \(name)",
                        action: { preview(true) }
                    )
                }
            }

            Group {
                if let waveformContent {
                    waveformContent()
                } else {
                    SampleWaveformView(
                        summary: summary,
                        loop: loop,
                        playheadProgress: playheadProgress,
                        cornerRadius: cornerRadius,
                        centerLineOpacity: centerLineOpacity
                    )
                }
            }
            .frame(height: waveformHeight)
            // Non-interactive so clicks over it reach whatever the caller places behind
            // the element (the pane row's background select gesture). The beacon
            // overlay sits outside this wrapper so its handles stay draggable.
            .allowsHitTesting(false)
            .overlay {
                if let beacons, waveformContent == nil {
                    WaveformBeaconOverlay(frames: frames, beacons: beacons)
                }
            }
            .accessibilityLabel("Waveform for \(name)")
        }
    }
}
