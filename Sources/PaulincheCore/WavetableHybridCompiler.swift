import Foundation

/// Builds the single Paula asset used by a hybrid wavetable instrument:
/// pitch-normalized PCM prelude followed by the ordinary frame bank. The
/// prelude's tail already contains the frame-zero handoff blend, so target
/// playback needs no second channel or runtime mixer.
public enum WavetableHybridCompiler {
    public struct Asset: Equatable, Sendable {
        public var frames: [Float]
        public var bodyOffsetBytes: Int

        public init(frames: [Float], bodyOffsetBytes: Int) {
            self.frames = frames
            self.bodyOffsetBytes = max(0, bodyOffsetBytes)
        }
    }

    /// `bank` replaces the shipped body when the target plays a shared
    /// window source instead of the contiguous frames.
    public static func compile(_ wavetable: WavetableInstrument, bank: [Float]? = nil) -> Asset {
        let body = bank ?? wavetable.frames
        guard let attack = wavetable.attack,
              !attack.frames.isEmpty,
              !attack.activeFrameRange.isEmpty,
              attack.metadata.sampleRate > 0
        else {
            return Asset(frames: body, bodyOffsetBytes: 0)
        }

        let normalizedRate = Double(wavetable.frameSize) * midiFrequency(
            Double(attack.rootNote.midiNote)
                + wavetable.tuningSemitones
                - (Double(attack.fineTuneCents) / 100)
        )
        let sourceFrames = attack.activeFrameRange.count
        let exactCount = Double(sourceFrames) * normalizedRate / attack.metadata.sampleRate
        // AUDxLEN counts words. Pick the nearest non-empty even length so the
        // body starts on a legal pointer without adding a phase-breaking pad.
        let preludeCount = max(2, Int(exactCount.rounded())) & ~1
        let sourceStep = attack.metadata.sampleRate / max(1, normalizedRate)
        var prelude = (0..<preludeCount).map { index in
            interpolated(
                attack,
                position: Double(attack.clampedStartOffsetFrame) + (Double(index) * sourceStep)
            ) * Float(attack.level)
        }

        let frameSize = max(1, wavetable.frameSize)
        let availableBodySamples = min(frameSize, wavetable.frames.count)
        if attack.crossfadeCycles > 0, availableBodySamples > 0 {
            let crossfadeCount = min(prelude.count, attack.crossfadeCycles * frameSize)
            let crossfadeStart = prelude.count - crossfadeCount
            let entryScale = Double(WavetableMacroCompiler.compile(wavetable).entries.first?.volumeScale ?? 0)
                / Double(WavetableTickMacro.Entry.unityVolumeScale)
            for offset in 0..<crossfadeCount {
                let progress = Float(offset) / Float(max(1, crossfadeCount))
                let body = wavetable.frames[offset % availableBodySamples] * Float(entryScale)
                let index = crossfadeStart + offset
                prelude[index] = (prelude[index] * (1 - progress)) + (body * progress)
            }
        }

        return Asset(
            frames: prelude + body,
            bodyOffsetBytes: prelude.count
        )
    }

    private static func interpolated(_ attack: WavetableAttack, position: Double) -> Float {
        let lower = min(attack.effectiveEndFrame - 1, max(attack.clampedStartOffsetFrame, Int(position)))
        let upper = min(attack.effectiveEndFrame - 1, lower + 1)
        let fraction = Float(max(0, min(1, position - Double(lower))))
        return attack.frames[lower] + ((attack.frames[upper] - attack.frames[lower]) * fraction)
    }

    private static func midiFrequency(_ midiNote: Double) -> Double {
        440 * pow(2, (midiNote - 69) / 12)
    }
}
