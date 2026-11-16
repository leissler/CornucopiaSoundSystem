import Foundation

/// Where an auditioned voice currently is, expressed against what the editor
/// draws rather than raw oscillator phase. A hybrid patch has two visual
/// segments — the PCM attack region and the wavetable frame bank — and a
/// plain progress scalar cannot say which one the voice is in.
public struct AuditionPlayhead: Equatable, Sendable {
    public enum Segment: Sendable {
        /// Inside the PCM attack region of a hybrid wavetable (including the
        /// baked crossfade tail — the PCM is still audible there).
        case attack
        /// The main segment: sample frames for a sample instrument, the
        /// frame bank (bank position, not intra-cycle phase) for a wavetable.
        case body
    }

    public var segment: Segment
    /// 0…1 within the segment.
    public var progress: Double

    public init(segment: Segment, progress: Double) {
        self.segment = segment
        self.progress = min(1, max(0, progress))
    }
}

/// Poll result for playhead telemetry. `pending` means a voice was triggered
/// but the render thread has not consumed the noteOn yet — the caller should
/// keep whatever it last displayed instead of flashing a stale or zero value.
public enum AuditionPlayheadPoll: Equatable, Sendable {
    case active(AuditionPlayhead)
    case pending
    case finished
}
