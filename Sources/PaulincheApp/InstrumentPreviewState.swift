import Foundation
import Observation
import PaulincheEngine

@MainActor
@Observable
final class InstrumentPreviewState {
    var instrumentID: UUID?
    var isLooped = false
    var playhead: AuditionPlayhead?

    func isPreviewing(_ instrumentID: UUID) -> Bool {
        self.instrumentID == instrumentID
    }

    func isLooping(_ instrumentID: UUID) -> Bool {
        self.instrumentID == instrumentID && isLooped
    }

    func playhead(for instrumentID: UUID) -> AuditionPlayhead? {
        self.instrumentID == instrumentID ? playhead : nil
    }

    /// Body-segment progress only — the value every consumer that draws a
    /// plain (non-hybrid) waveform strip can use directly. During a hybrid's
    /// PCM attack this is nil: an attack position has no meaningful x on a
    /// body-only strip.
    func playheadProgress(for instrumentID: UUID) -> Double? {
        guard let playhead = playhead(for: instrumentID), playhead.segment == .body else { return nil }
        return playhead.progress
    }

    /// Attack-segment progress of a hybrid wavetable; nil once the voice has
    /// handed off to the body (or for any non-hybrid instrument).
    func attackPlayheadProgress(for instrumentID: UUID) -> Double? {
        guard let playhead = playhead(for: instrumentID), playhead.segment == .attack else { return nil }
        return playhead.progress
    }

    /// `initialPlayhead` seeds the display at the audible start (a sample's
    /// start offset, a hybrid's attack), so the first frame doesn't flash at
    /// the wrong position before the first telemetry update arrives.
    func start(instrumentID: UUID, looped: Bool, initialPlayhead: AuditionPlayhead? = nil) {
        self.instrumentID = instrumentID
        self.isLooped = looped
        self.playhead = initialPlayhead ?? AuditionPlayhead(segment: .body, progress: 0)
    }

    func updatePlayhead(_ playhead: AuditionPlayhead, for instrumentID: UUID) -> Bool {
        guard self.instrumentID == instrumentID else { return false }
        self.playhead = playhead
        return true
    }

    func stop() {
        instrumentID = nil
        isLooped = false
        playhead = nil
    }
}
