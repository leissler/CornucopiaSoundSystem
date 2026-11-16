import XCTest
@testable import PaulincheCore

final class WavetableEditorTests: XCTestCase {
    func testGeneratedPulseInstrumentContainsFrameData() {
        let instrument = WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 16, duty: 0.25)

        XCTAssertEqual(instrument.frames.count, 16)
        XCTAssertEqual(instrument.frames.prefix(4), [1, 1, 1, 1])
        XCTAssertEqual(instrument.frames.dropFirst(4).first ?? 0, -1.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(instrument.frames.reduce(Float(0), +), 0, accuracy: 0.001)
    }

    func testGeneratedPulseFramesSweepDutyAcrossFrames() throws {
        let instrument = WavetableEditor.generatedInstrument(name: "PWM", waveform: .pulse, frameCount: 3, frameSize: 20)

        let first = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
        let last = try XCTUnwrap(WavetableEditor.frame(at: 2, in: instrument))

        XCTAssertLessThan(first.filter { $0 > 0 }.count, last.filter { $0 > 0 }.count)
    }

    func testGeneratedSawFramesSweepAsymmetryAcrossFrames() throws {
        let instrument = WavetableEditor.generatedInstrument(name: "SawPWM", waveform: .saw, frameCount: 3, frameSize: 20)

        let first = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
        let last = try XCTUnwrap(WavetableEditor.frame(at: 2, in: instrument))

        // Frame 0 sweeps to a short rise (duty ~0.10); frame 2 to a long rise
        // (duty ~0.90). Early in the cycle, the short-rise frame is already
        // further along than the long-rise frame.
        XCTAssertNotEqual(first, last)
        XCTAssertGreaterThan(first[1], last[1])
    }

    func testGeneratedSawSweepAtCenterMatchesClassicTriangle() throws {
        let saw = WavetableEditor.generatedInstrument(name: "SawSweep", waveform: .saw, frameCount: 3, frameSize: 20)
        let triangle = WavetableEditor.generatedInstrument(name: "Triangle", waveform: .triangle, frameSize: 20)

        // Frame 1 of 3 lands exactly at duty 0.5 — a symmetric rise/fall,
        // identical to today's plain triangle waveform.
        let middle = try XCTUnwrap(WavetableEditor.frame(at: 1, in: saw))
        for (swept, plain) in zip(middle, triangle.frames) {
            XCTAssertEqual(swept, plain, accuracy: 0.001)
        }
    }

    func testSingleFrameSawIgnoresDutyForBackwardCompatibility() {
        let lowDuty = WavetableEditor.generatedInstrument(name: "SawLow", waveform: .saw, frameSize: 16, duty: 0.1)
        let highDuty = WavetableEditor.generatedInstrument(name: "SawHigh", waveform: .saw, frameSize: 16, duty: 0.9)

        XCTAssertEqual(lowDuty.frames, highDuty.frames)
    }

    func testNoiseBankFramesAreDeterministicAndDistinctPerFrame() {
        let bank = WavetableEditor.noiseBankFrames(frameCount: 8, frameSize: 64, seed: 42)
        let again = WavetableEditor.noiseBankFrames(frameCount: 8, frameSize: 64, seed: 42)
        let reseeded = WavetableEditor.noiseBankFrames(frameCount: 8, frameSize: 64, seed: 43)

        XCTAssertEqual(bank.count, 8 * 64)
        XCTAssertEqual(bank, again)
        XCTAssertNotEqual(bank, reseeded)

        let frames = stride(from: 0, to: bank.count, by: 64).map { Array(bank[$0..<($0 + 64)]) }
        XCTAssertEqual(Set(frames.map { $0.map { Int(($0 * 1_000).rounded()) } }).count, 8)
    }

    func testNoiseBankFramesAreCenteredAndBroadband() {
        let bank = WavetableEditor.noiseBankFrames(frameCount: 4, frameSize: 64)
        let frames = stride(from: 0, to: bank.count, by: 64).map { Array(bank[$0..<($0 + 64)]) }

        for frame in frames {
            let mean = frame.reduce(Float(0), +) / Float(frame.count)
            let quantizedValues = Set(frame.map { Int(($0 * 1_000).rounded()) })
            XCTAssertLessThan(abs(mean), 0.001)
            XCTAssertGreaterThan(quantizedValues.count, 24)
            XCTAssertTrue(frame.allSatisfy { $0 >= -1 && $0 <= 1 })
        }
    }

    func testWavetableSynthProgramCodableRoundTrips() throws {
        var instrument = WavetableInstrument(name: "Synth", waveform: .pulse)
        instrument.synthProgram.pwm.isEnabled = true
        instrument.synthProgram.pwm.rate = 7.5
        instrument.synthProgram.pwm.delayDuration = 0.11
        instrument.synthProgram.pwm.fadeInDuration = 0.21
        instrument.synthProgram.vibrato.depthSemitones = 0.35
        instrument.synthProgram.vibrato.delayDuration = 0.14
        instrument.synthProgram.vibrato.fadeInDuration = 0.24
        instrument.synthProgram.frameScan.depthFrames = 3
        instrument.synthProgram.frameScan.delayDuration = 0.17
        instrument.synthProgram.frameScan.fadeInDuration = 0.27
        instrument.synthProgram.tremolo.delayDuration = 0.19
        instrument.synthProgram.tremolo.fadeInDuration = 0.31
        instrument.synthProgram.pitchEnvelope.isEnabled = true
        instrument.synthProgram.amplitudeEnvelope.release = 0.37
        instrument.timbre.filter.poleCount = 4
        instrument.variance = InstrumentVariance(
            pitchCents: 11,
            startOffsetFrames: 5,
            volumePercent: 17,
            bankStartFrames: 3,
            scanPhasePercent: 42
        )
        instrument.attack = WavetableAttack(
            name: "Mallet",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 22_050, channelCount: 1),
            frames: [-1, -0.25, 0.5, 1],
            source: SampleSource(kind: .file, detail: "/Samples/mallet.wav"),
            rootNote: Note(midiNote: 57)!,
            fineTuneCents: -7,
            level: 0.72,
            startOffsetFrame: 1,
            endFrame: 3,
            crossfadeCycles: 2
        )

        let data = try JSONEncoder().encode(instrument)
        let decoded = try JSONDecoder().decode(WavetableInstrument.self, from: data)

        XCTAssertEqual(decoded, instrument)
    }

    func testVarianceDecodesOlderPayloadWithNeutralWavetableMotion() throws {
        let data = Data("""
        {"pitchCents":11,"startOffsetFrames":5,"volumePercent":17}
        """.utf8)

        let variance = try JSONDecoder().decode(InstrumentVariance.self, from: data)

        XCTAssertEqual(variance.pitchCents, 11)
        XCTAssertEqual(variance.startOffsetFrames, 5)
        XCTAssertEqual(variance.volumePercent, 17)
        XCTAssertEqual(variance.bankStartFrames, 0)
        XCTAssertEqual(variance.scanPhasePercent, 0)
    }

    func testFilterBankDecodesOlderPayloadWithTwoPoles() throws {
        let data = Data("""
        {"isEnabled":true,"type":"lowpass","cutoffStart":0.8,"cutoffEnd":0.1,"resonance":0.7}
        """.utf8)

        let filter = try JSONDecoder().decode(WavetableFilterBank.self, from: data)

        XCTAssertEqual(filter.poleCount, 2)
    }

    func testSynthProgramDecodesOlderPayloadWithNeutralNewModulations() throws {
        let data = Data("""
        {
          "pwm": {"isEnabled": false, "shape": "triangle", "rate": 2.0, "depth": 0.2},
          "vibrato": {"isEnabled": false, "shape": "sine", "rate": 5.0, "depthSemitones": 0.2},
          "frameScan": {"isEnabled": false, "shape": "triangle", "rate": 1.0, "depthFrames": 1.0}
        }
        """.utf8)

        let program = try JSONDecoder().decode(WavetableSynthProgram.self, from: data)

        XCTAssertFalse(program.tremolo.isEnabled)
        XCTAssertEqual(program.pwm.delayDuration, 0)
        XCTAssertEqual(program.pwm.fadeInDuration, 0)
        XCTAssertEqual(program.vibrato.delayDuration, 0)
        XCTAssertEqual(program.vibrato.fadeInDuration, 0)
        XCTAssertEqual(program.frameScan.delayDuration, 0)
        XCTAssertEqual(program.frameScan.fadeInDuration, 0)
        XCTAssertEqual(program.tremolo.delayDuration, 0)
        XCTAssertEqual(program.tremolo.fadeInDuration, 0)
        XCTAssertFalse(program.amplitudeEnvelope.isEnabled)
        XCTAssertEqual(program.amplitudeEnvelope.release, 0.08)
        XCTAssertFalse(program.pitchEnvelope.isEnabled)
    }

    func testWavetableInstrumentDecodesOlderPayloadAndDropsRetiredInterpolation() throws {
        let data = Data("""
        {
          "id": "00000000-0000-0000-0000-000000000001",
          "name": "Old Synth",
          "waveform": "pulse",
          "frameCount": 1,
          "frameSize": 16,
          "frames": [],
          "interpolation": "linear",
          "envelope": {"attack": 0, "decay": 0.05, "sustain": 0.8, "release": 0.05},
          "vibrato": {"rate": 0, "depth": 0},
          "outputLevel": 1,
          "duty": 0.5,
          "synthProgram": {}
        }
        """.utf8)

        let instrument = try JSONDecoder().decode(WavetableInstrument.self, from: data)

        XCTAssertEqual(instrument.variance, InstrumentVariance())
        XCTAssertEqual(instrument.octaveOffset, 0)
        XCTAssertEqual(instrument.fineTuneCents, 0)
        XCTAssertNil(instrument.attack)

        let encoded = try JSONEncoder().encode(instrument)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertNil(object["interpolation"])
        XCTAssertNil(object["attack"])
    }

    func testWavetableAttackCopiesSampleDataInsteadOfLinkingItsSlot() {
        var source = SampleInstrument(
            name: "Hammer",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [0, 0.25, 0.5, 0.75],
            rootNote: Note(midiNote: 48)!,
            fineTuneCents: 12,
            outputLevel: 0.8,
            startOffsetFrame: 1,
            endFrame: 3
        )
        let attack = WavetableAttack(sample: source)
        source.replaceFrames(Array(repeating: -1, count: 4))

        XCTAssertEqual(attack.frames, [0, 0.25, 0.5, 0.75])
        XCTAssertEqual(attack.activeFrameRange, 1..<3)
        XCTAssertEqual(attack.rootNote.midiNote, 48)
        XCTAssertEqual(attack.fineTuneCents, 12)
        XCTAssertEqual(attack.level, 0.8)
        XCTAssertEqual(attack.sourceInstrumentID, source.id)
    }

    func testWavetableAttackCrossfadeFractionUsesBodyPitchAndClampsToTheAttack() {
        let midiNote = Double(Note(.c, octave: 4).midiNote)
        let bodyFrequency = 440 * pow(2, (midiNote - 69) / 12)
        let attack = WavetableAttack(
            name: "Long",
            metadata: SampleMetadata(frameCount: 1_000, sampleRate: 1_000, channelCount: 1),
            frames: Array(repeating: 0, count: 1_000),
            crossfadeCycles: 2
        )

        XCTAssertEqual(
            attack.crossfadeFraction(atBodyMIDINote: midiNote),
            (2 / bodyFrequency) / 1.0,
            accuracy: 1e-9
        )

        let shortAttack = WavetableAttack(
            name: "Short",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1),
            frames: [0],
            crossfadeCycles: WavetableAttack.maximumCrossfadeCycles
        )
        XCTAssertEqual(shortAttack.crossfadeFraction(atBodyMIDINote: midiNote), 1)
    }

    func testWavetableTuningClampsAndComputesCombinedSemitones() {
        let instrument = WavetableInstrument(
            name: "Detuned",
            waveform: .pulse,
            frameSize: 16,
            octaveOffset: 5,
            fineTuneCents: 250
        )

        XCTAssertEqual(instrument.octaveOffset, 2)
        XCTAssertEqual(instrument.fineTuneCents, 100)
        XCTAssertEqual(instrument.tuningSemitones, 25, accuracy: 1e-9)
    }

    func testSynthPresetsBuildNamedPlayableInstruments() {
        for preset in WavetableSynthPreset.allCases {
            let instrument = preset.instrument(name: "Preset")

            XCTAssertEqual(instrument.name, "Preset")
            XCTAssertEqual(instrument.frames.count, instrument.frameCount * instrument.frameSize)
            XCTAssertFalse(instrument.frames.isEmpty)
        }
    }

    func testPWMPresetsUseDenseBanksAndSmallMacroSteps() {
        for preset in [WavetableSynthPreset.slowPWM, .squarePWM] {
            let instrument = preset.instrument(name: preset.title)
            let macro = WavetableMacroCompiler.compile(instrument)
            let loop = Array(macro.entries.dropFirst(macro.loopStart))
            let cyclicLoop = loop + loop.prefix(1)
            let largestStep = zip(cyclicLoop, cyclicLoop.dropFirst())
                .map { abs($1.frameIndex - $0.frameIndex) }
                .max() ?? 0
            let visitedFrames = Set(loop.map(\.frameIndex))

            XCTAssertEqual(instrument.frameCount, 32, preset.title)
            XCTAssertEqual(instrument.frameSize, 64, preset.title)
            XCTAssertLessThanOrEqual(largestStep, 2, preset.title)
            XCTAssertGreaterThanOrEqual(visitedFrames.count, 12, preset.title)
        }
    }

    func testGeneratedPresetFramesAreDCCentered() {
        for preset in WavetableSynthPreset.allCases {
            let instrument = preset.instrument(name: preset.title)
            for frameIndex in 0..<instrument.frameCount {
                let frame = Array(instrument.frames[(frameIndex * instrument.frameSize)..<((frameIndex + 1) * instrument.frameSize)])
                let mean = frame.reduce(Float(0), +) / Float(frame.count)
                XCTAssertEqual(mean, 0, accuracy: 0.000_1, "\(preset.title), frame \(frameIndex)")
            }
        }
    }

    func testAmplitudeEnvelopeDecodesPreReleasePayload() throws {
        let data = Data("""
        {"isEnabled":true,"attack":0.01,"decay":0.2,"sustain":0.4}
        """.utf8)

        let envelope = try JSONDecoder().decode(WavetableAmplitudeEnvelope.self, from: data)

        XCTAssertEqual(envelope.release, 0.08)
        XCTAssertEqual(envelope.heldLevel(at: 0), 0)
        XCTAssertEqual(envelope.heldLevel(at: 1), 0.4)
    }

    func testEveryPresetDefaultsToLiveOCSPlayback() throws {
        var pattern = Pattern(id: 0, name: "Preset audit", rowCount: 64, channelCount: 4)
        let rowStride = pattern.rows.count / WavetableSynthPreset.allCases.count
        let instruments = WavetableSynthPreset.allCases.enumerated().map { index, preset -> Instrument in
            let row = index * rowStride
            pattern.rows[row].cells[index % 4] = PatternCell(
                note: Note(.c, octave: preset.category == .percussion ? 5 : 4),
                instrument: index,
                volume: 40
            )
            return .wavetable(preset.instrument(name: preset.title))
        }
        let song = PaulincheSong(
            title: "Preset audit",
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: instruments
        )

        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)
        let package = try XCTUnwrap(result.package)

        XCTAssertEqual(package.instruments.count, WavetableSynthPreset.allCases.count)
        XCTAssertFalse(package.instruments.contains { $0.mode == .bakeRecommended || $0.mode == .hostBakedOnly })
        XCTAssertTrue(package.instruments.allSatisfy { $0.mode == .liveMacro || $0.mode == .quantizedLiveMacro })
    }

    func testSetAndReadFrame() throws {
        var instrument = WavetableInstrument(name: "Custom", waveform: .custom, frameCount: 2, frameSize: 16)
        let frame = Array(repeating: Float(0.25), count: 16)

        WavetableEditor.setFrame(frame, at: 1, in: &instrument)

        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 1, in: instrument)), frame)
    }

    func testTrimFramesKeepsSelectedRange() {
        var instrument = WavetableInstrument(name: "Frames", waveform: .saw, frameCount: 3, frameSize: 16)
        WavetableEditor.setFrame(Array(repeating: 0.75, count: 16), at: 1, in: &instrument)

        WavetableEditor.trimFrames(1..<2, in: &instrument)

        XCTAssertEqual(instrument.frameCount, 1)
        XCTAssertEqual(instrument.frames, Array(repeating: 0.75, count: 16))
    }

    func testResizeCustomBankPreservesEveryFrameAndRepeatsLastWhenGrowing() throws {
        var instrument = WavetableInstrument(name: "Frames", waveform: .custom, frameCount: 2, frameSize: 16)
        let first = Array(repeating: Float(-0.25), count: 16)
        let second = Array(repeating: Float(0.75), count: 16)
        WavetableEditor.setFrame(first, at: 0, in: &instrument)
        WavetableEditor.setFrame(second, at: 1, in: &instrument)

        instrument.frames = WavetableEditor.resizedFrames(for: instrument, frameCount: 3, frameSize: 32)
        instrument.frameCount = 3
        instrument.frameSize = 32

        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument)), Array(repeating: -0.25, count: 32))
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 1, in: instrument)), Array(repeating: 0.75, count: 32))
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 2, in: instrument)), Array(repeating: 0.75, count: 32))
    }

    func testFrameInsertionDeletionAndMovementKeepWholeCycles() throws {
        var instrument = WavetableInstrument(name: "Frames", waveform: .custom, frameCount: 2, frameSize: 16)
        WavetableEditor.setFrame(Array(repeating: -1, count: 16), at: 0, in: &instrument)
        WavetableEditor.setFrame(Array(repeating: 1, count: 16), at: 1, in: &instrument)

        XCTAssertEqual(WavetableEditor.insertFrame(Array(repeating: 0.25, count: 16), at: 1, in: &instrument), 1)
        XCTAssertEqual(instrument.frameCount, 3)
        XCTAssertEqual(WavetableEditor.moveFrame(from: 1, to: 2, in: &instrument), 2)
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 1, in: instrument)), Array(repeating: 1, count: 16))
        XCTAssertEqual(WavetableEditor.removeFrame(at: 1, in: &instrument), 1)
        XCTAssertEqual(instrument.frameCount, 2)
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 1, in: instrument)), Array(repeating: 0.25, count: 16))
    }

    func testInterpolatedFramesBridgeAdjacentCycles() throws {
        var instrument = WavetableInstrument(name: "Morph", waveform: .custom, frameCount: 2, frameSize: 16)
        WavetableEditor.setFrame(Array(repeating: -1, count: 16), at: 0, in: &instrument)
        WavetableEditor.setFrame(Array(repeating: 1, count: 16), at: 1, in: &instrument)

        XCTAssertEqual(WavetableEditor.insertInterpolatedFrames(after: 0, count: 3, in: &instrument), 1..<4)

        XCTAssertEqual(instrument.frameCount, 5)
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 1, in: instrument)), Array(repeating: -0.5, count: 16))
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 2, in: instrument)), Array(repeating: 0, count: 16))
        XCTAssertEqual(try XCTUnwrap(WavetableEditor.frame(at: 3, in: instrument)), Array(repeating: 0.5, count: 16))
    }

    func testDrawingFillsSkippedSamplesInEitherDirection() {
        let silent = Array(repeating: Float.zero, count: 16)

        let forwards = WavetableEditor.drawing(
            in: silent,
            fromIndex: 2,
            fromValue: -1,
            toIndex: 6,
            toValue: 1
        )
        let backwards = WavetableEditor.drawing(
            in: silent,
            fromIndex: 6,
            fromValue: 1,
            toIndex: 2,
            toValue: -1
        )

        XCTAssertEqual(Array(forwards[2...6]), [-1, -0.5, 0, 0.5, 1])
        XCTAssertEqual(forwards, backwards)
    }

    func testFrameShapesAndTransformsRemainBounded() {
        let sine = WavetableEditor.shapedFrame(.sine, size: 32)
        let noisy = WavetableEditor.shapedFrame(.noise, size: 32, noiseSeed: 42)
        let normalized = WavetableEditor.transformedFrame([0.1, -0.5, 0.25], using: .normalize)
        let centered = WavetableEditor.transformedFrame([0.25, 0.5, 0.75], using: .removeDC)

        XCTAssertEqual(sine.count, 32)
        XCTAssertEqual(sine[0], 0, accuracy: 0.000_1)
        XCTAssertTrue(noisy.allSatisfy { (-1...1).contains($0) })
        XCTAssertEqual(noisy.reduce(Float.zero, +), 0, accuracy: 0.000_1)
        XCTAssertEqual(normalized, [0.2, -1, 0.5])
        XCTAssertEqual(centered.reduce(Float.zero, +), 0, accuracy: 0.000_1)
        XCTAssertEqual(WavetableEditor.transformedFrame([1, 0, -1], using: .invert), [-1, 0, 1])
        XCTAssertEqual(WavetableEditor.transformedFrame([1, 0, -1], using: .reverse), [-1, 0, 1])
    }

    func testFilterBankSweepReducesHighFrequencyEnergyAcrossFrames() throws {
        let instrument = WavetableInstrument(
            name: "Sweep",
            waveform: .saw,
            frameCount: 8,
            frameSize: 64,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 1, cutoffEnd: 0.05, resonance: 0)
            )
        )

        XCTAssertEqual(instrument.frames.count, 8 * 64)
        // A closing lowpass must strip the saw's upper harmonics: compare the
        // 9th harmonic's amplitude between the open and the closed frame.
        func ninthHarmonicAmplitude(frameIndex: Int) -> Double {
            let frame = WavetableEditor.frame(at: frameIndex, in: instrument) ?? []
            var sumCos = 0.0
            var sumSin = 0.0
            for (index, value) in frame.enumerated() {
                let angle = 2 * Double.pi * 9 * Double(index) / Double(frame.count)
                sumCos += Double(value) * cos(angle)
                sumSin += Double(value) * sin(angle)
            }
            return (2.0 / Double(frame.count)) * (sumCos * sumCos + sumSin * sumSin).squareRoot()
        }
        XCTAssertGreaterThan(ninthHarmonicAmplitude(frameIndex: 0), ninthHarmonicAmplitude(frameIndex: 7) * 10)
    }

    func testFilterResonanceBoostsCutoffRegion() throws {
        func frameAmplitude(resonance: Double) throws -> Float {
            let instrument = WavetableInstrument(
                name: "Reso",
                waveform: .saw,
                frameCount: 2,
                frameSize: 64,
                timbre: WavetableTimbre(
                    filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 0.4, cutoffEnd: 0.4, resonance: resonance)
                )
            )
            let frame = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
            return frame.map { abs($0) }.max() ?? 0
        }

        // Resonance pushes the pre-normalization peak up; the bank is then
        // normalized to <= 1, so compare against the flat variant's peak.
        let flat = try frameAmplitude(resonance: 0)
        let resonant = try frameAmplitude(resonance: 0.9)
        XCTAssertEqual(resonant, 1.0, accuracy: 0.01)
        XCTAssertLessThan(flat, 1.0)
    }

    func testAdditionalFilterPolesSteepenTheRolloff() throws {
        func harmonicRatio(poles: Int) throws -> Double {
            let instrument = WavetableInstrument(
                name: "Slope",
                waveform: .saw,
                frameCount: 2,
                frameSize: 64,
                timbre: WavetableTimbre(
                    filter: WavetableFilterBank(
                        isEnabled: true,
                        type: .lowpass,
                        cutoffStart: 0.3,
                        cutoffEnd: 0.3,
                        poleCount: poles,
                        resonance: 0
                    )
                )
            )
            let frame = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
            return harmonicAmplitude(9, in: frame) / harmonicAmplitude(1, in: frame)
        }

        let onePole = try harmonicRatio(poles: 1)
        let fourPole = try harmonicRatio(poles: 4)

        XCTAssertLessThan(fourPole, onePole * 0.25)
    }

    func testMaximumResonanceAddsControlledSelfOscillationAtCutoff() throws {
        func cutoffAmplitude(resonance: Double) throws -> Double {
            let instrument = WavetableInstrument(
                name: "Self Oscillation",
                waveform: .triangle,
                frameCount: 2,
                frameSize: 64,
                timbre: WavetableTimbre(
                    filter: WavetableFilterBank(
                        isEnabled: true,
                        type: .lowpass,
                        cutoffStart: 0.4,
                        cutoffEnd: 0.4,
                        poleCount: 4,
                        resonance: resonance
                    )
                )
            )
            let frame = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
            // 32^0.4 rounds to harmonic 4, matching the filter's normalized
            // cutoff mapping. A triangle has virtually no even harmonics,
            // making the generated oscillation unambiguous.
            return harmonicAmplitude(4, in: frame)
        }

        let belowThreshold = try cutoffAmplitude(resonance: 0.9)
        let oscillating = try cutoffAmplitude(resonance: 1)

        XCTAssertGreaterThan(oscillating, 0.5)
        XCTAssertGreaterThan(oscillating, belowThreshold * 10)
    }

    func testRingModSweepKeepsFrameZeroDryAndChangesLastFrame() throws {
        let instrument = WavetableInstrument(
            name: "Ring",
            waveform: .triangle,
            frameCount: 8,
            frameSize: 64,
            timbre: WavetableTimbre(
                ringMod: WavetableRingModulation(isEnabled: true, harmonic: 5, depth: 1, sweepsAcrossBank: true)
            )
        )

        let base = WavetableEditor.generatedFrames(waveform: .triangle, frameCount: 1, frameSize: 64)
        let first = try XCTUnwrap(WavetableEditor.frame(at: 0, in: instrument))
        let last = try XCTUnwrap(WavetableEditor.frame(at: 7, in: instrument))
        XCTAssertEqual(zip(first, base).map { abs($0 - $1) }.max() ?? 1, 0, accuracy: 0.001)
        XCTAssertGreaterThan(zip(last, base).map { abs($0 - $1) }.max() ?? 0, 0.2)
    }

    func testRegeneratedFramesKeepCustomBaseCycle() throws {
        var instrument = WavetableInstrument(name: "Drawn", waveform: .custom, frameCount: 1, frameSize: 16)
        let drawn: [Float] = (0..<16).map { $0 < 8 ? 0.5 : -0.5 }
        WavetableEditor.setFrame(drawn, at: 0, in: &instrument)
        instrument.frameCount = 4
        // Dormant timbre flags must never regenerate over a custom bank —
        // custom is literal data; the flags only survive for the round-trip
        // back to a generated waveform.
        instrument.timbre.ringMod = WavetableRingModulation(isEnabled: true, harmonic: 2, depth: 1, sweepsAcrossBank: true)

        instrument.frames = WavetableEditor.regeneratedFrames(for: instrument)

        XCTAssertEqual(instrument.frames.count, 4 * 16)
        for frameIndex in 0..<4 {
            let frame = try XCTUnwrap(WavetableEditor.frame(at: frameIndex, in: instrument))
            XCTAssertEqual(zip(frame, drawn).map { abs($0 - $1) }.max() ?? 1, 0, accuracy: 0.001)
        }
    }

    /// Bench regression 2026-07-21: visiting Custom force-disabled the timbre
    /// generators, so switching back left saw and triangle with the identical
    /// duty-asymmetry sweep bank. With dormant flags the round-trip restores
    /// the exact pre-custom bank and the two waveforms stay distinct.
    func testCustomRoundTripRestoresTimbreBankAndKeepsSawTriangleDistinct() {
        func makeInstrument(_ waveform: ChipWaveform) -> WavetableInstrument {
            var instrument = WavetableInstrument(name: "Roundtrip", waveform: waveform, frameCount: 8, frameSize: 32)
            instrument.timbre.filter = WavetableFilterBank(
                isEnabled: true,
                type: .lowpass,
                cutoffStart: 0.9,
                cutoffEnd: 0.1,
                resonance: 0.5
            )
            instrument.frames = WavetableEditor.regeneratedFrames(for: instrument)
            return instrument
        }

        var saw = makeInstrument(.saw)
        let originalSawFrames = saw.frames

        saw.waveform = .custom
        saw.waveform = .saw
        saw.frames = WavetableEditor.regeneratedFrames(for: saw)

        XCTAssertEqual(saw.frames, originalSawFrames)

        let triangle = makeInstrument(.triangle)
        XCTAssertNotEqual(saw.frames, triangle.frames)
    }

    /// Cutoff 0.4 maps to harmonic 4 at frame size 64 (pow(32, 0.4) ≈ 4), so
    /// the notch comb sits on harmonics 4, 8, 12, …
    private func notchFilteredSaw(notchCount: Int) -> [Float] {
        WavetableEditor.generatedFrames(
            waveform: .saw,
            frameCount: 1,
            frameSize: 64,
            timbre: WavetableTimbre(filter: WavetableFilterBank(
                isEnabled: true,
                type: .notch,
                cutoffStart: 0.4,
                cutoffEnd: 0.4,
                poleCount: 2,
                resonance: 0.6,
                notchCount: notchCount
            ))
        )
    }

    func testNotchFilterRemovesTheCutoffHarmonicAndKeepsNeighbors() {
        let plain = WavetableEditor.generatedFrames(waveform: .saw, frameCount: 1, frameSize: 64)
        let filtered = notchFilteredSaw(notchCount: 1)

        let notchRatio = harmonicAmplitude(4, in: filtered) / harmonicAmplitude(4, in: plain)
        let neighborRatio = harmonicAmplitude(2, in: filtered) / harmonicAmplitude(2, in: plain)
        XCTAssertLessThan(notchRatio, 0.1, "the notched harmonic all but disappears")
        XCTAssertGreaterThan(neighborRatio, 0.7, "harmonics away from the notch survive")
    }

    func testNotchCombAttenuatesIntegerMultiplesOfTheCutoff() {
        let plain = WavetableEditor.generatedFrames(waveform: .saw, frameCount: 1, frameSize: 64)
        let single = notchFilteredSaw(notchCount: 1)
        let comb = notchFilteredSaw(notchCount: 3)

        let secondNotchSingle = harmonicAmplitude(8, in: single) / harmonicAmplitude(8, in: plain)
        let secondNotchComb = harmonicAmplitude(8, in: comb) / harmonicAmplitude(8, in: plain)
        let thirdNotchComb = harmonicAmplitude(12, in: comb) / harmonicAmplitude(12, in: plain)
        XCTAssertGreaterThan(secondNotchSingle, 0.5, "one notch leaves harmonic 8 alone")
        XCTAssertLessThan(secondNotchComb, 0.1, "three notches also cut harmonic 8")
        XCTAssertLessThan(thirdNotchComb, 0.1, "and harmonic 12")
    }

    func testNotchUsesItsOwnResonanceBandWhileOtherTypesKeepTheirQ() {
        // Low Q is neutral for LP/BP/HP but a brickwall for a notch, so the
        // notch maps resonance onto a much narrower band of its own.
        XCTAssertEqual(WavetableFilterBank(type: .lowpass, resonance: 0.6).effectiveQ, 6.2, accuracy: 0.001)
        XCTAssertEqual(WavetableFilterBank(type: .bandpass, resonance: 0).effectiveQ, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(WavetableFilterBank(type: .notch, resonance: 0).effectiveQ, 2.9)
        XCTAssertGreaterThan(
            WavetableFilterBank(type: .notch, resonance: 0.6).effectiveQ,
            WavetableFilterBank(type: .lowpass, resonance: 0.6).effectiveQ
        )
    }

    func testAudibleNotchCountStopsAtTheCyclesTopHarmonic() {
        let filter = WavetableFilterBank(type: .notch, notchCount: 5)
        // Cutoff 0.82 maps to harmonic ~17 of 32 — only the base notch fits.
        XCTAssertEqual(filter.audibleNotchCount(cutoff: 0.82, frameSize: 64), 1)
        // Cutoff 0.36 maps to ~3.5, so all five multiples stay in range.
        XCTAssertEqual(filter.audibleNotchCount(cutoff: 0.36, frameSize: 64), 5)
        // A longer cycle reaches further up the comb.
        XCTAssertGreaterThan(
            filter.audibleNotchCount(cutoff: 0.6, frameSize: 256),
            filter.audibleNotchCount(cutoff: 0.6, frameSize: 64)
        )
    }

    func testNotchesBeyondTheTopHarmonicChangeNothing() {
        func filtered(notchCount: Int) -> [Float] {
            WavetableEditor.generatedFrames(
                waveform: .saw,
                frameCount: 1,
                frameSize: 64,
                timbre: WavetableTimbre(filter: WavetableFilterBank(
                    isEnabled: true,
                    type: .notch,
                    cutoffStart: 0.82,
                    cutoffEnd: 0.82,
                    notchCount: notchCount
                ))
            )
        }
        XCTAssertEqual(filtered(notchCount: 5), filtered(notchCount: 1), "out-of-range notches are no-ops")
    }

    private func harmonicAmplitude(_ harmonic: Int, in frame: [Float]) -> Double {
        guard !frame.isEmpty else { return 0 }
        var sumCos = 0.0
        var sumSin = 0.0
        for (index, value) in frame.enumerated() {
            let angle = 2 * Double.pi * Double(harmonic) * Double(index) / Double(frame.count)
            sumCos += Double(value) * cos(angle)
            sumSin += Double(value) * sin(angle)
        }
        return (2.0 / Double(frame.count)) * hypot(sumCos, sumSin)
    }
}
