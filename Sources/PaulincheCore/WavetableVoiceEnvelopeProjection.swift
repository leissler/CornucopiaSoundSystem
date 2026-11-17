import Foundation

/// Shared held-note amplitude and natural-lifetime projection for static pattern
/// analysis and realtime feedback. Gate release is deliberately outside this
/// type because it needs an explicit note-off event and voice state.
public struct WavetableVoiceEnvelopeProjection: Equatable, Sendable {
    public let naturalEndSeconds: Double?
    public let chipMacro: WavetableTickMacro

    private let envelope: WavetableAmplitudeEnvelope

    public init(instrument: WavetableInstrument, macro: WavetableTickMacro? = nil) {
        self.envelope = instrument.synthProgram.amplitudeEnvelope
        self.chipMacro = macro ?? WavetableMacroCache.shared.macro(for: instrument)

        guard envelope.isEnabled, envelope.sustain <= 0.000_001 else {
            self.naturalEndSeconds = nil
            return
        }

        let duration = max(0, envelope.attack + envelope.decay)
        self.naturalEndSeconds = ceil(duration * WavetableMacroCompiler.tickRate)
            / WavetableMacroCompiler.tickRate
    }

    public func heldLevel(at elapsedSeconds: Double) -> Double {
        let seconds = max(0, elapsedSeconds.isFinite ? elapsedSeconds : 0)
        let tick = Int(seconds * WavetableMacroCompiler.tickRate)
        return Double(chipMacro.entry(atTick: tick).volumeScale)
            / Double(WavetableTickMacro.Entry.unityVolumeScale)
    }

    public func isNaturallyFinished(at elapsedSeconds: Double) -> Bool {
        guard let naturalEndSeconds else { return false }
        return elapsedSeconds >= naturalEndSeconds
    }
}
