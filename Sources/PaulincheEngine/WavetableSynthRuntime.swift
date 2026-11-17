import Foundation
import PaulincheCore

struct WavetableSynthRenderState {
    var phase: Double
    var elapsedFrames: Double
    var releaseElapsedFrames: Double?
    var releaseStartEnvelopeLevel: Double
    var isFinished: Bool
    /// Pattern tick at the trigger for Pattern bank motion, applied from
    /// the first tick without shifting the note's pitch/volume envelopes.
    /// Note clock keeps the legacy beat-grid seed for the macro loop only.
    /// Nil leaves an audition or free-running voice unanchored.
    var chipLoopAnchorTick: Int?
    /// Per-trigger deviation from the programmed timbre-sweep/frame-scan
    /// bank start, measured in bank frames.
    var bankStartOffsetFrames: Double
    /// Per-trigger positive phase offset for the frame-scan LFO, in cycles.
    var frameScanPhaseOffsetCycles: Double
    /// The bank frame currently cycling, latched like Paula latches AUDxLC:
    /// a tick-boundary frame change becomes audible only at the next loop
    /// wrap, never mid-cycle. Callers that rebuild this state per sample must
    /// carry the value across calls or the latch degenerates to an immediate
    /// (clicking) swap. Nil latches the current tick's frame on first render.
    var activeChipFrameIndex: Int?
    var bankFrameOverride: Int?
    var cachedBodyTick = Int.min
    var cachedBankFrameOverride: Int?
    var cachedChipLoopAnchorTick: Int?
    var cachedPatternTimbre = false
    var cachedPeriodScale = WavetableTickMacro.Entry.unityPeriodScale
    var cachedAmplitude = 1.0
    var cachedVariedFrameIndex = 0
    var cachedTargetNote = Double.nan
    var cachedSampleRate = Double.nan
    var cachedBaseFrequency = 0.0
    var cachedAttackSourceIncrement = 0.0
    var cachedAttackDurationFrames = 0.0
    var cachedCrossfadeFrames = 0.0
    var cachedCrossfadeStartFrame = 0.0

    init(
        phase: Double,
        elapsedFrames: Double,
        releaseElapsedFrames: Double? = nil,
        releaseStartEnvelopeLevel: Double = 1,
        isFinished: Bool = false,
        activeChipFrameIndex: Int? = nil,
        chipLoopAnchorTick: Int? = nil,
        bankStartOffsetFrames: Double = 0,
        frameScanPhaseOffsetCycles: Double = 0,
        bankFrameOverride: Int? = nil
    ) {
        self.phase = phase
        self.elapsedFrames = elapsedFrames
        self.releaseElapsedFrames = releaseElapsedFrames
        self.releaseStartEnvelopeLevel = releaseStartEnvelopeLevel
        self.isFinished = isFinished
        self.activeChipFrameIndex = activeChipFrameIndex
        self.chipLoopAnchorTick = chipLoopAnchorTick
        self.bankStartOffsetFrames = bankStartOffsetFrames
        self.frameScanPhaseOffsetCycles = frameScanPhaseOffsetCycles
        self.bankFrameOverride = bankFrameOverride
    }
}

/// Replays the compiled 50 Hz tick macro exactly like the OCS player:
/// nearest-frame lookup, 8-bit sample values, period/volume that step on tick
/// boundaries, and frame pointers that latch at the loop wrap. What macOS
/// plays here is what Paula plays. (The former per-sample "smooth" style was
/// removed 2026-07-20.)
enum WavetableSynthRuntime {
    private struct AttackPlayback {
        var sourcePosition: Double
        var durationFrames: Double
        var crossfadeStartFrame: Double
        var crossfadeProgress: Double
        var bodyElapsedFrames: Double
    }

    /// Begins release without changing oscillator or modulation phase.
    /// The current A-D-S level is captured once, so releasing during attack or
    /// decay can never jump upward before fading to silence.
    static func beginRelease(
        wavetable: borrowing WavetableInstrument,
        state: inout WavetableSynthRenderState,
        sampleRate: Double
    ) {
        guard state.releaseElapsedFrames == nil, !state.isFinished else { return }
        let seconds = state.elapsedFrames / max(1, sampleRate)
        state.releaseStartEnvelopeLevel = wavetable.synthProgram.amplitudeEnvelope.heldLevel(at: seconds)
        state.releaseElapsedFrames = 0
        if state.releaseStartEnvelopeLevel <= 0.000_001 {
            state.isFinished = true
        }
    }

    static func render(
        wavetable: borrowing WavetableInstrument,
        macro: WavetableTickMacro? = nil,
        midiNote: Int,
        state: inout WavetableSynthRenderState,
        sampleRate: Double,
        volume: Double,
        semitoneOffset: Double = 0,
        headroom: Double = WavetableInstrument.defaultOscillatorHeadroom
    ) -> Float {
        guard !state.isFinished, !wavetable.frames.isEmpty, wavetable.frameSize > 0 else { return 0 }

        let attackPlayback = attackPlayback(
            wavetable: wavetable,
            midiNote: midiNote,
            elapsedFrames: state.elapsedFrames,
            sampleRate: sampleRate,
            semitoneOffset: semitoneOffset,
            state: &state
        )
        let attackValue: Float? = if let attackPlayback,
                                     let attack = wavetable.attack,
                                     attackPlayback.sourcePosition < Double(attack.effectiveEndFrame) {
            interpolatedAttackValue(attack, position: attackPlayback.sourcePosition) * Float(attack.level)
        } else {
            nil
        }
        let shouldRenderBody = attackPlayback == nil
            || state.elapsedFrames >= (attackPlayback?.crossfadeStartFrame ?? 0)
        let bodyValue = shouldRenderBody
            ? renderBody(
                wavetable: wavetable,
                macro: macro,
                midiNote: midiNote,
                bodyElapsedFrames: attackPlayback?.bodyElapsedFrames ?? state.elapsedFrames,
                state: &state,
                sampleRate: sampleRate,
                semitoneOffset: semitoneOffset
            )
            : 0

        let hybridValue: Float
        if let attackPlayback, let attackValue {
            let blend = Float(attackPlayback.crossfadeProgress)
            hybridValue = (attackValue * (1 - blend)) + (bodyValue * blend)
        } else {
            hybridValue = bodyValue
        }

        let release = releaseScale(wavetable: wavetable, state: state, sampleRate: sampleRate)
        advance(wavetable: wavetable, state: &state, sampleRate: sampleRate)
        return hybridValue * Float(
            clamped(volume, min: 0, max: 1)
                * wavetable.outputLevel
                * clamped(headroom, min: 0, max: 1)
                * release
        )
    }

    /// Playhead position against what the editor draws: the PCM attack region
    /// while the transient still sounds, afterwards the *bank* position
    /// (latched frame + intra-cycle phase over the frame count) — the value a
    /// playhead over the concatenated frame strip can map 1:1. Intra-cycle
    /// phase alone is useless telemetry: sampled at UI rate it aliases into
    /// jitter, and during the attack it never moves at all.
    static func playheadTelemetry(
        wavetable: borrowing WavetableInstrument,
        midiNote: Int,
        phase: Double,
        elapsedFrames: Double,
        activeChipFrameIndex: Int?,
        sampleRate: Double,
        semitoneOffset: Double
    ) -> AuditionPlayhead {
        var scratchState = WavetableSynthRenderState(phase: phase, elapsedFrames: elapsedFrames)
        if let playback = attackPlayback(
            wavetable: wavetable,
            midiNote: midiNote,
            elapsedFrames: elapsedFrames,
            sampleRate: sampleRate,
            semitoneOffset: semitoneOffset,
            state: &scratchState
        ), playback.durationFrames > 0, elapsedFrames < playback.durationFrames {
            return AuditionPlayhead(segment: .attack, progress: elapsedFrames / playback.durationFrames)
        }

        let frameSize = max(1, wavetable.frameSize)
        let frameCount = max(1, min(wavetable.frameCount, wavetable.frames.count / frameSize))
        let frameIndex = min(frameCount - 1, max(0, activeChipFrameIndex ?? 0))
        let bankProgress = (Double(frameIndex) + min(1, max(0, phase))) / Double(frameCount)
        return AuditionPlayhead(segment: .body, progress: bankProgress)
    }

    private static func renderBody(
        wavetable: borrowing WavetableInstrument,
        macro providedMacro: WavetableTickMacro?,
        midiNote: Int,
        bodyElapsedFrames: Double,
        state: inout WavetableSynthRenderState,
        sampleRate: Double,
        semitoneOffset: Double
    ) -> Float {
        let safeSampleRate = max(1, sampleRate)
        let tick = Int(bodyElapsedFrames * WavetableMacroCompiler.tickRate / safeSampleRate)
        let patternTimbre = wavetable.synthProgram.timbreClock == .pattern
        if tick != state.cachedBodyTick
            || state.bankFrameOverride != state.cachedBankFrameOverride
            || state.chipLoopAnchorTick != state.cachedChipLoopAnchorTick
            || patternTimbre != state.cachedPatternTimbre
        {
            let macro: WavetableTickMacro
            if let providedMacro {
                macro = providedMacro
            } else {
                macro = WavetableMacroCache.shared.macro(for: copy wavetable)
            }
            let macroTick = macro.entryIndex(atTick: tick, anchorTick: patternTimbre ? nil : state.chipLoopAnchorTick)
            let entry = macro.entries[macroTick]
            let timbreTick = patternTimbre
                ? macro.entryIndex(atTick: tick + (state.chipLoopAnchorTick ?? 0), anchorTick: nil)
                : macroTick
            // The variance lookup wants the wall-clock time this entry stands
            // for, which is its index scaled back up by the entry hold length.
            let variedFrameIndex: Int
            if let override = state.bankFrameOverride {
                variedFrameIndex = override
            } else if !patternTimbre,
                      macro.bankTiming == nil,
                      state.bankStartOffsetFrames == 0,
                      state.frameScanPhaseOffsetCycles == 0 {
                variedFrameIndex = entry.frameIndex
            } else {
                variedFrameIndex = WavetableMacroCompiler.frameIndex(
                    for: copy wavetable,
                    seconds: Double(macro.bankTick(atEntry: timbreTick)) / WavetableMacroCompiler.tickRate,
                    bankStartOffsetFrames: state.bankStartOffsetFrames,
                    frameScanPhaseOffsetCycles: state.frameScanPhaseOffsetCycles
                )
            }
            state.cachedBodyTick = tick
            state.cachedBankFrameOverride = state.bankFrameOverride
            state.cachedChipLoopAnchorTick = state.chipLoopAnchorTick
            state.cachedPatternTimbre = patternTimbre
            state.cachedPeriodScale = entry.periodScale
            state.cachedAmplitude = Double(entry.volumeScale) / Double(WavetableTickMacro.Entry.unityVolumeScale)
            state.cachedVariedFrameIndex = variedFrameIndex
        }

        let targetNote = Double(midiNote) + semitoneOffset + wavetable.tuningSemitones
        if targetNote != state.cachedTargetNote || safeSampleRate != state.cachedSampleRate {
            state.cachedTargetNote = targetNote
            state.cachedSampleRate = safeSampleRate
            state.cachedBaseFrequency = midiFrequency(targetNote)
            state.cachedAttackSourceIncrement = 0
        }
        let baseFrequency = state.cachedBaseFrequency
        let frequency = baseFrequency * Double(WavetableTickMacro.Entry.unityPeriodScale) / Double(state.cachedPeriodScale)
        let variedFrameIndex = state.cachedVariedFrameIndex
        let frameIndex = state.activeChipFrameIndex ?? variedFrameIndex
        let value = chipFrameValue(wavetable: wavetable, frameIndex: frameIndex, phase: state.phase)
        let amplitude = state.cachedAmplitude

        let advancedPhase = state.phase + (frequency / safeSampleRate)
        if advancedPhase >= 1 || state.activeChipFrameIndex == nil {
            state.activeChipFrameIndex = variedFrameIndex
        }
        state.phase = advancedPhase.truncatingRemainder(dividingBy: 1)
        return value * Float(amplitude)
    }

    private static func attackPlayback(
        wavetable: borrowing WavetableInstrument,
        midiNote: Int,
        elapsedFrames: Double,
        sampleRate: Double,
        semitoneOffset: Double,
        state: inout WavetableSynthRenderState
    ) -> AttackPlayback? {
        guard let attack = wavetable.attack,
              !attack.frames.isEmpty,
              !attack.activeFrameRange.isEmpty,
              attack.metadata.sampleRate > 0
        else { return nil }

        let safeSampleRate = max(1, sampleRate)
        let targetNote = Double(midiNote) + semitoneOffset + wavetable.tuningSemitones
        if targetNote != state.cachedTargetNote
            || safeSampleRate != state.cachedSampleRate
            || state.cachedAttackSourceIncrement <= 0
        {
            let attackSemitones = targetNote
                - Double(attack.rootNote.midiNote)
                + (Double(attack.fineTuneCents) / 100)
            let sourceIncrement = attack.metadata.sampleRate / safeSampleRate
                * pow(2, attackSemitones / 12)
            guard sourceIncrement > 0 else { return nil }

            let durationFrames = Double(attack.activeFrameRange.count) / sourceIncrement
            let bodyFrequency = midiFrequency(targetNote)
            let requestedCrossfadeFrames = Double(attack.crossfadeCycles) * safeSampleRate / max(1, bodyFrequency)
            let crossfadeFrames = min(durationFrames, requestedCrossfadeFrames)
            let crossfadeStart = max(0, durationFrames - crossfadeFrames)

            state.cachedTargetNote = targetNote
            state.cachedSampleRate = safeSampleRate
            state.cachedBaseFrequency = bodyFrequency
            state.cachedAttackSourceIncrement = sourceIncrement
            state.cachedAttackDurationFrames = durationFrames
            state.cachedCrossfadeFrames = crossfadeFrames
            state.cachedCrossfadeStartFrame = crossfadeStart
        }

        let sourceIncrement = state.cachedAttackSourceIncrement
        let durationFrames = state.cachedAttackDurationFrames
        let crossfadeFrames = state.cachedCrossfadeFrames
        let crossfadeStart = state.cachedCrossfadeStartFrame
        let progress: Double
        if crossfadeFrames > 0, elapsedFrames >= crossfadeStart {
            progress = clamped((elapsedFrames - crossfadeStart) / crossfadeFrames, min: 0, max: 1)
        } else if elapsedFrames >= durationFrames {
            progress = 1
        } else {
            progress = 0
        }
        return AttackPlayback(
            sourcePosition: Double(attack.clampedStartOffsetFrame) + (elapsedFrames * sourceIncrement),
            durationFrames: durationFrames,
            crossfadeStartFrame: crossfadeStart,
            crossfadeProgress: progress,
            // The body oscillator is audible during the baked handoff, but
            // its envelopes/LFO macro remain at tick zero until the PCM
            // region actually ends. The OCS player follows the same rule.
            bodyElapsedFrames: max(0, elapsedFrames - durationFrames)
        )
    }

    private static func interpolatedAttackValue(_ attack: borrowing WavetableAttack, position: Double) -> Float {
        let lowerIndex = Int(position)
        guard attack.frames.indices.contains(lowerIndex), lowerIndex < attack.effectiveEndFrame else { return 0 }
        let upperIndex = min(attack.effectiveEndFrame - 1, lowerIndex + 1)
        let fraction = Float(position - Double(lowerIndex))
        let lower = quantizedPCM8(attack.frames[lowerIndex])
        let upper = quantizedPCM8(attack.frames[upperIndex])
        return lower + ((upper - lower) * fraction)
    }

    private static func quantizedPCM8(_ value: Float) -> Float {
        Float(Int((min(1, max(-1, value)) * 127).rounded())) / 127
    }

    private static func chipFrameValue(wavetable: borrowing WavetableInstrument, frameIndex: Int, phase: Double) -> Float {
        let frameSize = max(1, wavetable.frameSize)
        let frameCount = max(1, min(wavetable.frameCount, wavetable.frames.count / frameSize))
        let start = min(frameCount - 1, max(0, frameIndex)) * frameSize
        let sampleIndex = Int(phase * Double(frameSize)) % frameSize
        guard start + sampleIndex < wavetable.frames.count else { return 0 }
        let value = wavetable.frames[start + sampleIndex]
        return Float(Int((min(1, max(-1, value)) * 127).rounded())) / 127
    }

    private static func releaseScale(
        wavetable: borrowing WavetableInstrument,
        state: WavetableSynthRenderState,
        sampleRate: Double
    ) -> Double {
        guard let releaseElapsedFrames = state.releaseElapsedFrames else { return 1 }
        let duration = effectiveReleaseDuration(wavetable.synthProgram.amplitudeEnvelope)
        let progress = releaseElapsedFrames / max(1, duration * max(1, sampleRate))
        return 1 - clamped(progress, min: 0, max: 1)
    }

    private static func effectiveReleaseDuration(_ envelope: WavetableAmplitudeEnvelope) -> Double {
        // Even a nominally instant note-off gets a tiny de-click ramp; volume
        // cannot change faster than the 50 Hz OCS tick grid anyway.
        let minimum = 1.0 / WavetableMacroCompiler.tickRate
        let requested = envelope.isEnabled ? envelope.release : 0.008
        return max(minimum, requested)
    }

    private static func advance(
        wavetable: borrowing WavetableInstrument,
        state: inout WavetableSynthRenderState,
        sampleRate: Double
    ) {
        state.elapsedFrames += 1
        guard let releaseElapsedFrames = state.releaseElapsedFrames else { return }
        let next = releaseElapsedFrames + 1
        state.releaseElapsedFrames = next
        let duration = effectiveReleaseDuration(wavetable.synthProgram.amplitudeEnvelope)
        if next >= duration * max(1, sampleRate) {
            state.isFinished = true
        }
    }

    private static func midiFrequency(_ midiNote: Double) -> Double {
        440.0 * pow(2.0, (midiNote - 69) / 12.0)
    }

    private static func clamped(_ value: Double, min lower: Double, max upper: Double) -> Double {
        min(upper, max(lower, value))
    }
}
