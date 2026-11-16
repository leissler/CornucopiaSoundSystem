import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class WavetableSynthRuntimeTests: XCTestCase {
    func testSequenceGateResumesAndRetriggerRestartsAtFirstStep() {
        var wave = constantInstrument(envelope: .init())
        wave.synthProgram.stepSequence = .init(isEnabled: true, ticksPerStep: 2,
            steps: [.init(id: 0, volume: 0), .init(id: 1, pitch: 12, volume: 32)])
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        for frame in 0..<240 {
            let sample = render(wave, state: &state)
            XCTAssertEqual(sample, (frame / 40) % 2 == 0 ? 0 : 0.5, accuracy: 0.001)
            XCTAssertFalse(state.isFinished)
        }
        state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        XCTAssertEqual(render(wave, state: &state), 0)
        state.elapsedFrames = 60
        let phase = state.phase
        XCTAssertEqual(render(wave, state: &state), 0.5, accuracy: 0.001)
        // An octave step doubles the oscillator phase increment.
        XCTAssertEqual(state.phase - phase, 2 * 261.625565 / 1_000, accuracy: 0.001)
    }

    func testPatternTimbreStartsAtCurrentFrameWithAFreshAmplitudeAttack() {
        var wave = WavetableInstrument(name: "Ride", frameCount: 32, frameSize: 32,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .saw, rate: 0.3125, depthFrames: 31),
                amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.04, decay: 0.1, sustain: 0.6),
                timbreClock: .pattern
            ))
        let base = WavetableMacroCompiler.compile(wave)
        for anchor in [40, 80, 120] {
            var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0, chipLoopAnchorTick: anchor)
            XCTAssertEqual(render(wave, state: &state), 0)
            XCTAssertEqual(state.activeChipFrameIndex, base.entry(atTick: anchor).frameIndex)
            XCTAssertNotEqual(state.activeChipFrameIndex, 0)
        }
        wave.synthProgram.timbreClock = .note
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0, chipLoopAnchorTick: 80)
        _ = render(wave, state: &state)
        XCTAssertEqual(state.activeChipFrameIndex, 0)
    }

    func testADSRReleaseStartsAtCurrentLevelAndFinishes() {
        let instrument = constantInstrument(
            envelope: WavetableAmplitudeEnvelope(
                isEnabled: true,
                attack: 0.1,
                decay: 0.1,
                sustain: 0.5,
                release: 0.1
            )
        )
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)

        var held: Float = 0
        for _ in 0..<200 {
            held = render(instrument, state: &state)
        }
        WavetableSynthRuntime.beginRelease(wavetable: instrument, state: &state, sampleRate: 1_000)
        let releaseStart = render(instrument, state: &state)

        var releaseMiddle: Float = 0
        for _ in 0..<49 {
            releaseMiddle = render(instrument, state: &state)
        }
        for _ in 0..<50 {
            _ = render(instrument, state: &state)
        }

        // The macro quantizes the held envelope to 50 Hz ticks: after 200
        // samples at 1 kHz the last render falls into tick 9 (t = 0.18 s),
        // still on the decay slope.
        XCTAssertEqual(held, 0.6, accuracy: 0.02)
        XCTAssertEqual(releaseStart, 0.5, accuracy: 0.02)
        XCTAssertEqual(releaseMiddle, 0.25, accuracy: 0.02)
        XCTAssertTrue(state.isFinished)
        XCTAssertEqual(render(instrument, state: &state), 0)
    }

    func testReleaseDuringAttackNeverJumpsToFullLevel() {
        let instrument = constantInstrument(
            envelope: WavetableAmplitudeEnvelope(
                isEnabled: true,
                attack: 0.1,
                decay: 0.1,
                sustain: 0.5,
                release: 0.1
            )
        )
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        var beforeRelease: Float = 0
        for _ in 0..<50 {
            beforeRelease = render(instrument, state: &state)
        }

        WavetableSynthRuntime.beginRelease(wavetable: instrument, state: &state, sampleRate: 1_000)
        let afterRelease = render(instrument, state: &state)

        XCTAssertLessThanOrEqual(afterRelease, 0.51)
        XCTAssertGreaterThanOrEqual(afterRelease, beforeRelease)
    }

    func testChipVoiceUsesTickSizedDeclickForDisabledEnvelope() {
        let instrument = constantInstrument(envelope: WavetableAmplitudeEnvelope())
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        _ = render(instrument, state: &state)

        WavetableSynthRuntime.beginRelease(wavetable: instrument, state: &state, sampleRate: 1_000)
        let first = render(instrument, state: &state)
        for _ in 0..<19 {
            _ = render(instrument, state: &state)
        }

        XCTAssertEqual(first, 1, accuracy: 0.001)
        XCTAssertTrue(state.isFinished)
    }

    func testFreshRetriggerRestartsAttackAndOscillatorPhase() {
        let instrument = constantInstrument(
            envelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.1, decay: 0, sustain: 1, release: 0.1)
        )
        var oldState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        for _ in 0..<80 {
            _ = render(instrument, state: &oldState)
        }
        var retriggeredState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)

        let oldLevel = render(instrument, state: &oldState)
        let retriggeredLevel = render(instrument, state: &retriggeredState)

        XCTAssertGreaterThan(oldLevel, 0.75)
        XCTAssertEqual(retriggeredLevel, 0, accuracy: 0.000_1)
        XCTAssertEqual(retriggeredState.elapsedFrames, 1)
    }

    func testPWMPresetsStayCenteredAndBoundedAcrossMusicalRange() {
        let sampleRate = 11_025.0
        let sampleCount = Int(sampleRate * 2)
        for preset in [WavetableSynthPreset.slowPWM, .squarePWM] {
            let instrument = preset.instrument(name: preset.title)
            for midiNote in [36, 60, 84] {
                var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
                var sum = Double(0)
                var peak = Float(0)
                for _ in 0..<sampleCount {
                    let sample = WavetableSynthRuntime.render(
                        wavetable: instrument,
                        midiNote: midiNote,
                        state: &state,
                        sampleRate: sampleRate,
                        volume: 1,
                        headroom: 1
                    )
                    XCTAssertTrue(sample.isFinite, "\(preset.title), MIDI \(midiNote)")
                    sum += Double(sample)
                    peak = max(peak, abs(sample))
                }

                XCTAssertEqual(sum / Double(sampleCount), 0, accuracy: 0.012, "\(preset.title), MIDI \(midiNote)")
                XCTAssertLessThanOrEqual(peak, Float(instrument.outputLevel + 0.001), "\(preset.title), MIDI \(midiNote)")
                XCTAssertGreaterThan(peak, 0.2, "\(preset.title), MIDI \(midiNote)")
            }
        }
    }

    func testHeadroomLinearlyScalesWavetableOutput() {
        let instrument = constantInstrument(
            envelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.01, decay: 0.01, sustain: 1, release: 0.01)
        )

        func peak(headroom: Double) -> Float {
            var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
            var peak: Float = 0
            for _ in 0..<64 {
                let sample = WavetableSynthRuntime.render(
                    wavetable: instrument,
                    midiNote: 60,
                    state: &state,
                    sampleRate: 1_000,
                    volume: 1,
                    headroom: headroom
                )
                peak = max(peak, abs(sample))
            }
            return peak
        }

        let full = peak(headroom: 1)
        let half = peak(headroom: 0.5)
        XCTAssertGreaterThan(full, 0.01)
        XCTAssertEqual(half, full * 0.5, accuracy: 1e-5)
    }

    func testOctaveOffsetDoublesOscillatorFrequency() {
        let untuned = constantInstrument(envelope: WavetableAmplitudeEnvelope())
        var tuned = untuned
        tuned.octaveOffset = 1

        var untunedState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        var tunedState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        _ = render(untuned, state: &untunedState)
        _ = render(tuned, state: &tunedState)

        // One octave up doubles the phase increment per sample.
        XCTAssertEqual(tunedState.phase, untunedState.phase * 2, accuracy: 1e-9)
    }

    func testFineTuneCentsShiftsFrequencyBySemitoneRatio() {
        let untuned = constantInstrument(envelope: WavetableAmplitudeEnvelope())
        var tuned = untuned
        tuned.fineTuneCents = 100

        var untunedState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        var tunedState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        _ = render(untuned, state: &untunedState)
        _ = render(tuned, state: &tunedState)

        let semitoneRatio = pow(2.0, 1.0 / 12.0)
        XCTAssertEqual(tunedState.phase, untunedState.phase * semitoneRatio, accuracy: 1e-9)
    }

    func testTickBoundaryFrameChangeLatchesAtLoopWrap() {
        // Two frames with opposite constant signs make a mid-cycle swap
        // immediately visible in the rendered values: with Paula's loop-wrap
        // latch the sign may only flip when the phase wraps, never inside a
        // cycle.
        let low = Array(repeating: Float(-1), count: 16)
        let high = Array(repeating: Float(1), count: 16)
        var instrument = WavetableInstrument(
            name: "Latch Probe",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: low + high,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .square, rate: 12, depthFrames: 1)
            )
        )
        instrument.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope()

        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        var previousPhase = 1.0
        var signFlipsInsideCycle = 0
        var signFlips = 0
        var previousSign: Float = 0
        for _ in 0..<8_000 {
            let phaseBefore = state.phase
            let sample = WavetableSynthRuntime.render(
                wavetable: instrument,
                midiNote: 60,
                state: &state,
                sampleRate: 8_000,
                volume: 1,
                headroom: 1
            )
            let sign: Float = sample > 0 ? 1 : (sample < 0 ? -1 : 0)
            if sign != 0, previousSign != 0, sign != previousSign {
                signFlips += 1
                let wrapped = phaseBefore < previousPhase
                if !wrapped {
                    signFlipsInsideCycle += 1
                }
            }
            if sign != 0 {
                previousSign = sign
            }
            previousPhase = phaseBefore
        }

        XCTAssertGreaterThan(signFlips, 2, "frame scan must actually alternate frames")
        XCTAssertEqual(signFlipsInsideCycle, 0, "frame swaps must latch at the loop wrap")
    }

    func testPerTriggerBankAndScanVarianceSelectTheInitialFrame() {
        let low = Array(repeating: Float(-1), count: 16)
        let high = Array(repeating: Float(1), count: 16)
        let instrument = WavetableInstrument(
            name: "Motion Variance Probe",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: low + high,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(
                    isEnabled: true,
                    shape: .triangle,
                    rate: 1,
                    depthFrames: 1
                )
            )
        )
        var neutralState = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        var bankState = WavetableSynthRenderState(
            phase: 0,
            elapsedFrames: 0,
            bankStartOffsetFrames: 1
        )
        var scanState = WavetableSynthRenderState(
            phase: 0,
            elapsedFrames: 0,
            frameScanPhaseOffsetCycles: 0.5
        )

        let neutral = render(instrument, state: &neutralState)
        let bankVaried = render(instrument, state: &bankState)
        let scanVaried = render(instrument, state: &scanState)

        XCTAssertLessThan(neutral, -0.9)
        XCTAssertGreaterThan(bankVaried, 0.9)
        XCTAssertGreaterThan(scanVaried, 0.9)
    }

    func testHybridPlaysPCMTransientBeforeWavetableBody() {
        var instrument = constantInstrument(envelope: WavetableAmplitudeEnvelope())
        instrument.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 100, sampleRate: 1_000, channelCount: 1),
            frames: Array(repeating: -1, count: 100),
            rootNote: Note(midiNote: 60)!,
            crossfadeCycles: 0
        )
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)

        let first = render(instrument, state: &state)
        for _ in 1..<100 {
            XCTAssertLessThan(render(instrument, state: &state), -0.99)
        }
        let firstBodySample = render(instrument, state: &state)

        XCTAssertLessThan(first, -0.99)
        XCTAssertGreaterThan(firstBodySample, 0.99)
    }

    func testHybridBodyEnvelopeStartsAtHandoffInsteadOfNoteOn() {
        var instrument = constantInstrument(
            envelope: WavetableAmplitudeEnvelope(
                isEnabled: true,
                attack: 0.1,
                decay: 0,
                sustain: 1,
                release: 0.1
            )
        )
        instrument.attack = WavetableAttack(
            name: "Long Pick",
            metadata: SampleMetadata(frameCount: 100, sampleRate: 1_000, channelCount: 1),
            frames: Array(repeating: -1, count: 100),
            rootNote: Note(midiNote: 60)!,
            crossfadeCycles: 0
        )
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        for _ in 0..<100 {
            _ = render(instrument, state: &state)
        }

        let bodyAtHandoff = render(instrument, state: &state)
        for _ in 0..<40 {
            _ = render(instrument, state: &state)
        }
        let bodyAfterFortyMilliseconds = render(instrument, state: &state)

        XCTAssertEqual(bodyAtHandoff, 0, accuracy: 0.000_1)
        XCTAssertEqual(bodyAfterFortyMilliseconds, 0.4, accuracy: 0.02)
    }

    func testReleaseDuringHybridAttackFinishesWithoutStartingBody() {
        var instrument = constantInstrument(envelope: WavetableAmplitudeEnvelope())
        instrument.attack = WavetableAttack(
            name: "Long Pick",
            metadata: SampleMetadata(frameCount: 1_000, sampleRate: 1_000, channelCount: 1),
            frames: Array(repeating: -1, count: 1_000),
            rootNote: Note(midiNote: 60)!,
            crossfadeCycles: 0
        )
        var state = WavetableSynthRenderState(phase: 0, elapsedFrames: 0)
        for _ in 0..<10 {
            _ = render(instrument, state: &state)
        }

        WavetableSynthRuntime.beginRelease(wavetable: instrument, state: &state, sampleRate: 1_000)
        var renderedPositiveBody = false
        for _ in 0..<40 {
            renderedPositiveBody = renderedPositiveBody || render(instrument, state: &state) > 0
        }

        XCTAssertTrue(state.isFinished)
        XCTAssertFalse(renderedPositiveBody)
    }

    private func constantInstrument(envelope: WavetableAmplitudeEnvelope) -> WavetableInstrument {
        WavetableInstrument(
            name: "Envelope Probe",
            waveform: .custom,
            frameCount: 1,
            frameSize: 16,
            frames: Array(repeating: 1, count: 16),
            synthProgram: WavetableSynthProgram(amplitudeEnvelope: envelope)
        )
    }

    private func render(
        _ instrument: WavetableInstrument,
        state: inout WavetableSynthRenderState
    ) -> Float {
        WavetableSynthRuntime.render(
            wavetable: instrument,
            midiNote: 60,
            state: &state,
            sampleRate: 1_000,
            volume: 1,
            headroom: 1
        )
    }
}
