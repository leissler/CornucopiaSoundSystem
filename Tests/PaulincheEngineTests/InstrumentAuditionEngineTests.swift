import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class InstrumentAuditionEngineTests: XCTestCase {
    func testKeyModeCyclesPolyphonicMonophonicArpeggio() {
        XCTAssertEqual(AuditionVoiceMode.polyphonic.next, .monophonic)
        XCTAssertEqual(AuditionVoiceMode.monophonic.next, .arpeggio)
        XCTAssertEqual(AuditionVoiceMode.arpeggio.next, .polyphonic)
        XCTAssertFalse(AuditionVoiceMode.monophonic.recordsChordsAsArpeggios)
        XCTAssertTrue(AuditionVoiceMode.arpeggio.recordsChordsAsArpeggios)
    }

    func testVoiceAllocationDefaultsToPolyphonicAndTracksHeldNotes() {
        var allocation = AuditionVoiceAllocation()

        allocation.noteOn(60)
        allocation.noteOn(64)

        XCTAssertEqual(allocation.mode, .polyphonic)
        XCTAssertEqual(allocation.activeNoteIDs, [60, 64])
    }

    func testMonophonicVoiceAllocationUsesLastNotePriorityAndFallsBack() {
        var allocation = AuditionVoiceAllocation()
        allocation.noteOn(60)
        allocation.noteOn(64)

        allocation.setMode(.monophonic)
        XCTAssertEqual(allocation.activeNoteIDs, [64])

        allocation.noteOff(64)
        XCTAssertEqual(allocation.activeNoteIDs, [60])
    }

    func testSwitchingBackToPolyphonicRestoresAllHeldNotes() {
        var allocation = AuditionVoiceAllocation(mode: .monophonic)
        allocation.noteOn(60)
        allocation.noteOn(64)

        allocation.setMode(.polyphonic)

        XCTAssertEqual(allocation.activeNoteIDs, [60, 64])
    }

    func testArpeggioVoiceAllocationUsesOneLastPriorityVoice() {
        var allocation = AuditionVoiceAllocation(mode: .arpeggio)
        allocation.noteOn(60)
        allocation.noteOn(64)

        XCTAssertEqual(allocation.activeNoteIDs, [64])
        XCTAssertTrue(allocation.isActive(64))
        XCTAssertFalse(allocation.isActive(60))
    }

    func testDefaultAuditionGainMatchesTrackerChannelGain() {
        XCTAssertEqual(
            InstrumentAuditionEngine.trackerMatchedOutputGain,
            1.0 / Double(PaulincheConstants.channelCount),
            accuracy: 0.0001
        )
    }

    func testMixedAuditionOutputIsAttenuatedAfterVoiceRendering() {
        let gain = Float(InstrumentAuditionEngine.trackerMatchedOutputGain)

        XCTAssertEqual(
            InstrumentAuditionEngine.outputSample(fromMixedSample: 0.8, outputGain: gain),
            0.2,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            InstrumentAuditionEngine.outputSample(fromMixedSample: -0.8, outputGain: gain),
            -0.2,
            accuracy: 0.0001
        )
    }

    func testMixedAuditionOutputUsesThePlaybackSoftLimiterAfterGain() {
        let positive = InstrumentAuditionEngine.outputSample(fromMixedSample: 8, outputGain: 0.25)
        let negative = InstrumentAuditionEngine.outputSample(fromMixedSample: -8, outputGain: 0.25)

        XCTAssertGreaterThan(positive, 0.9)
        XCTAssertLessThan(positive, 1)
        XCTAssertEqual(negative, -positive, accuracy: 0.0001)
    }

    func testMasterGainIsAppliedAfterTheTrackerMatchedAuditionGain() {
        XCTAssertEqual(
            InstrumentAuditionEngine.outputSample(fromMixedSample: 0.4, outputGain: 0.25, masterGain: 3),
            0.3,
            accuracy: 0.0001
        )
    }

    func testMasterGainRampReachesTargetWithoutAOneSampleJump() {
        var ramp = MasterGainRamp(1)
        ramp.setTarget(3, sampleRate: 1_000, immediately: false)

        let first = ramp.next()
        XCTAssertGreaterThan(first, 1)
        XCTAssertLessThan(first, 3)
        for _ in 1..<10 {
            _ = ramp.next()
        }
        XCTAssertEqual(ramp.current, 3, accuracy: 0.0001)
    }

    func testSampleOffsetEffectOverridesInstrumentStartPhase() {
        let sample = SampleInstrument(
            name: "Offset",
            metadata: SampleMetadata(frameCount: 128, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 128),
            rootNote: Note(.c, octave: 4),
            startOffsetFrame: 80
        )
        var defaultRandomizer = InstrumentVarianceRandomizer(seed: 1)
        var effectRandomizer = InstrumentVarianceRandomizer(seed: 1)

        let defaultPhase = InstrumentPlaybackVariance.startPhase(
            for: .sample(sample),
            randomizer: &defaultRandomizer
        )
        let effectPhase = InstrumentPlaybackVariance.startPhase(
            for: .sample(sample),
            effectOffsetFrames: 24,
            randomizer: &effectRandomizer
        )

        XCTAssertEqual(defaultPhase, 80)
        XCTAssertEqual(effectPhase, 24)
    }

    func testWavetableMotionVarianceStaysWithinConfiguredRanges() {
        let wavetable = WavetableInstrument(
            name: "Motion",
            frameCount: 9,
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(
                    isEnabled: true,
                    startPosition: 0.5,
                    endPosition: 1,
                    duration: 1
                )
            ),
            variance: InstrumentVariance(bankStartFrames: 3, scanPhasePercent: 40)
        )

        let motions = (0..<128).map { seed -> InstrumentPlaybackVariance.WavetableMotion in
            var randomizer = InstrumentVarianceRandomizer(seed: UInt64(seed))
            return InstrumentPlaybackVariance.wavetableMotion(
                for: .wavetable(wavetable),
                randomizer: &randomizer
            )
        }

        XCTAssertTrue(motions.allSatisfy { (-3...3).contains($0.bankStartOffsetFrames) })
        XCTAssertTrue(motions.allSatisfy { (0...0.4).contains($0.frameScanPhaseOffsetCycles) })
        XCTAssertTrue(motions.contains { $0.bankStartOffsetFrames < 0 })
        XCTAssertTrue(motions.contains { $0.bankStartOffsetFrames > 0 })
    }

    func testWavetableMotionVarianceIsNeutralForSamples() {
        let sample = SampleInstrument(
            name: "Sample",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1),
            frames: [0]
        )
        var randomizer = InstrumentVarianceRandomizer(seed: 1)

        let motion = InstrumentPlaybackVariance.wavetableMotion(
            for: .sample(sample),
            randomizer: &randomizer
        )

        XCTAssertEqual(motion, InstrumentPlaybackVariance.WavetableMotion.neutral)
    }

    // MARK: - Prewarm

    func testPrewarmIsIdempotentAndDoesNotThrow() {
        let engine = InstrumentAuditionEngine()
        defer { engine.stop() }

        engine.prewarm()
        engine.prewarm()

        // A second prewarm after stop should also be safe.
        engine.stop()
        engine.prewarm()
    }

    func testPrewarmAllowsImmediateNoteOnWithoutColdStart() throws {
        let engine = InstrumentAuditionEngine()
        defer { engine.stop() }
        engine.prewarm()

        // After prewarm, noteOn must not throw — the engine is already running.
        let sample = SampleInstrument(
            name: "Click",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 44_100, channelCount: 1),
            frames: [1, -1, 1, -1]
        )
        try engine.noteOn(Note(.c, octave: 4), velocity: 100, instrument: .sample(sample))
        engine.noteOff(Note(.c, octave: 4))
    }

    // MARK: - Realtime command rendering

    func testMonophonicOverlappingNoteOnHardRetriggersTheVoice() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        engine.setVoiceMode(.monophonic)
        let square = SampleInstrument(
            name: "Retrigger",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 44_100, channelCount: 1),
            frames: [1, -1],
            rootNote: Note(.c, octave: 4),
            loop: SampleLoop(startFrame: 0, endFrame: 2)
        )

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(square))
        XCTAssertGreaterThan(engine.renderFramesForTesting(1)[0], 0)

        try engine.noteOn(Note(.e, octave: 4), velocity: 127, instrument: .sample(square))
        XCTAssertGreaterThan(
            engine.renderFramesForTesting(1)[0],
            0,
            "a legato note-on must restart at the sample attack, not continue the old arpeggio voice"
        )
    }

    func testNoteOnAndOffBeforeTheNextRenderStillProducesAnAudibleAttack() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )

        let sample = SampleInstrument(
            name: "Click",
            metadata: SampleMetadata(frameCount: 256, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.5, count: 256),
            rootNote: Note(.c, octave: 4)
        )

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(sample))
        engine.noteOff(Note(.c, octave: 4))
        let rendered = engine.renderFramesForTesting(96)

        XCTAssertTrue(rendered.prefix(64).allSatisfy { abs($0) > 0.1 })
        XCTAssertTrue(rendered.dropFirst(64).allSatisfy { $0 == 0 })
        XCTAssertNil(engine.playheadProgressForTesting(forInstrumentID: sample.id))
    }

    func testTrackerVolumeZeroKeepsPatternAuditionSilent() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let note = Note(.c, octave: 6)
        let instrument = Instrument.wavetable(WavetableInstrument(name: "Noise Snare"))

        try engine.noteOn(note, trackerVolume: 0, instrument: instrument)
        let rendered = engine.renderFramesForTesting(64)

        XCTAssertTrue(rendered.allSatisfy { $0 == 0 })
    }

    func testTrackerVolumeOverridesSampleInstrumentDefaultVolume() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let note = Note(.c, octave: 4)
        let sample = SampleInstrument(
            name: "Quiet Default",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 1, count: 4),
            defaultVolume: 16,
            rootNote: note
        )

        try engine.noteOn(note, trackerVolume: 32, instrument: .sample(sample))
        let rendered = engine.renderFramesForTesting(1)

        XCTAssertEqual(rendered[0], 0.5, accuracy: 0.0001)
    }

    func testPerformancePadsWithTheSameRootNoteUseIndependentVoiceIDs() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let root = Note(.c, octave: 4)
        let first = SampleInstrument(
            name: "First",
            metadata: SampleMetadata(frameCount: 512, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.2, count: 512),
            rootNote: root
        )
        let second = SampleInstrument(
            name: "Second",
            metadata: SampleMetadata(frameCount: 512, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.3, count: 512),
            rootNote: root
        )
        let firstVoice = try XCTUnwrap(AuditionVoiceID.performancePad(0))
        let secondVoice = try XCTUnwrap(AuditionVoiceID.performancePad(1))

        try engine.noteOn(root, velocity: 127, instrument: .sample(first), voiceID: firstVoice)
        try engine.noteOn(root, velocity: 127, instrument: .sample(second), voiceID: secondVoice)
        let mixed = engine.renderFramesForTesting(1)

        XCTAssertGreaterThan(mixed[0], 0.3)
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: first.id))
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: second.id))

        engine.noteOff(root, voiceID: firstVoice)
        _ = engine.renderFramesForTesting(96)
        XCTAssertNil(engine.playheadProgressForTesting(forInstrumentID: first.id))
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: second.id))
    }

    func testInstrumentShortcutReusesOneVoiceOutsideMIDIAndPadRanges() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let root = Note(.c, octave: 4)
        let first = SampleInstrument(
            name: "First",
            metadata: SampleMetadata(frameCount: 512, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.2, count: 512),
            rootNote: root
        )
        let second = SampleInstrument(
            name: "Second",
            metadata: SampleMetadata(frameCount: 512, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.3, count: 512),
            rootNote: root
        )
        let voice = AuditionVoiceID.instrumentShortcut

        XCTAssertGreaterThan(voice.rawValue, 127)
        XCTAssertFalse((0..<16).compactMap(AuditionVoiceID.performancePad).contains(voice))

        try engine.noteOn(root, velocity: 112, instrument: .sample(first), voiceID: voice)
        _ = engine.renderFramesForTesting(1)
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: first.id))

        try engine.noteOn(root, velocity: 112, instrument: .sample(second), voiceID: voice)
        _ = engine.renderFramesForTesting(1)
        XCTAssertNil(engine.playheadProgressForTesting(forInstrumentID: first.id))
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: second.id))
    }

    func testControlCommandDuringRenderDoesNotRewindVoicePhase() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let frames = (0..<256).map { Float($0) / 512 }
        let sample = SampleInstrument(
            name: "Ramp",
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: 44_100, channelCount: 1),
            frames: frames,
            rootNote: Note(.c, octave: 4),
            loop: SampleLoop(startFrame: 0, endFrame: frames.count)
        )

        try engine.noteOn(
            Note(.c, octave: 4),
            velocity: 127,
            instrument: .sample(sample),
            mode: .sustained
        )
        let rendered = engine.renderFramesForTesting(64) { frame in
            if frame == 32 {
                engine.setMasterGain(1)
            }
        }

        XCTAssertGreaterThan(rendered[32], rendered[31])
        XCTAssertGreaterThan(rendered[63], rendered[32])
        XCTAssertEqual(
            engine.playheadProgressForTesting(forInstrumentID: sample.id) ?? -1,
            64.0 / 255.0,
            accuracy: 0.001
        )
    }

    func testRapidCommandBurstRemainsBoundedAndLeavesNoStuckVoice() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        let sample = SampleInstrument(
            name: "Click",
            metadata: SampleMetadata(frameCount: 256, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.5, count: 256),
            rootNote: Note(.c, octave: 4)
        )

        for _ in 0..<200 {
            try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(sample))
            engine.noteOff(Note(.c, octave: 4))
        }
        let rendered = engine.renderFramesForTesting(96)

        XCTAssertTrue(rendered.prefix(64).contains { abs($0) > 0.1 })
        XCTAssertTrue(rendered.dropFirst(64).allSatisfy { $0 == 0 })
        XCTAssertNil(engine.playheadProgressForTesting(forInstrumentID: sample.id))
    }

    func testNoteOnPublishesPlayheadProgressForActiveInstrument() throws {
        let engine = InstrumentAuditionEngine()
        defer { engine.stop() }
        engine.prewarm()

        let sample = SampleInstrument(
            name: "Sustained",
            metadata: SampleMetadata(frameCount: 1024, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.5, count: 1024),
            loop: SampleLoop(startFrame: 0, endFrame: 1024)
        )
        let instrument = Instrument.sample(sample)
        try engine.noteOn(Note(.c, octave: 4), velocity: 100, instrument: instrument, mode: .sustained)

        // The control-side binding exposes a pending voice immediately; render
        // progress itself is published through per-note atomics.
        XCTAssertNotNil(engine.playheadProgressForTesting(forInstrumentID: sample.id))

        engine.noteOff(Note(.c, octave: 4))
    }

    func testNoteOffDuringRenderDoesNotCorruptVoiceState() async throws {
        // Verify that the lock-free command handoff does not leave a stuck
        // voice when noteOff arrives while the audio thread is active.
        let engine = InstrumentAuditionEngine()
        defer { engine.stop() }
        engine.prewarm()

        let sample = SampleInstrument(
            name: "Sustained",
            metadata: SampleMetadata(frameCount: 1024, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0.5, count: 1024),
            loop: SampleLoop(startFrame: 0, endFrame: 1024)
        )
        let instrument = Instrument.sample(sample)

        try engine.noteOn(Note(.c, octave: 4), velocity: 100, instrument: instrument, mode: .sustained)
        // Let a render cycle or two run so the voice is actively rendering.
        try await Task.sleep(for: .milliseconds(20))
        engine.noteOff(Note(.c, octave: 4))
        // Let the render callback process the noteOff and publish the cleared
        // playhead state.
        try await Task.sleep(for: .milliseconds(40))

        XCTAssertNil(engine.playheadProgressForTesting(forInstrumentID: sample.id))
    }
}

extension InstrumentAuditionEngineTests {
    func testHybridWavetableTelemetryReportsAttackThenBody() throws {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        // 4410 frames at the root pitch = a 100 ms attack at the 44.1 kHz
        // engine rate, so the segment boundary sits at frame 4410 exactly.
        let attackFrames = (0..<4_410).map { Float(sin(Double($0) * 0.3)) * 0.5 }
        let attack = WavetableAttack(
            name: "Transient",
            metadata: SampleMetadata(frameCount: attackFrames.count, sampleRate: 44_100, channelCount: 1),
            frames: attackFrames,
            rootNote: Note(.c, octave: 4),
            crossfadeCycles: 0
        )
        let wavetable = WavetableInstrument(name: "Hybrid", waveform: .pulse, frameCount: 4, attack: attack)

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .wavetable(wavetable), mode: .sustained)
        _ = engine.renderFramesForTesting(512)

        guard case let .active(early) = engine.playhead(forInstrumentID: wavetable.id) else {
            return XCTFail("Expected an active playhead during the PCM attack")
        }
        XCTAssertEqual(early.segment, .attack)
        XCTAssertEqual(early.progress, 512.0 / 4_410.0, accuracy: 0.05)

        _ = engine.renderFramesForTesting(8_192)

        guard case let .active(late) = engine.playhead(forInstrumentID: wavetable.id) else {
            return XCTFail("Expected an active playhead in the wavetable body")
        }
        XCTAssertEqual(late.segment, .body)
        XCTAssertLessThanOrEqual(late.progress, 1)
    }
}

/// Legacy-shaped accessor so existing assertions keep reading naturally:
/// nil = no bound voice, 0 = voice pending, otherwise segment progress.
private extension InstrumentAuditionEngine {
    func playheadProgressForTesting(forInstrumentID instrumentID: UUID) -> Double? {
        switch playhead(forInstrumentID: instrumentID) {
            case .finished: nil
            case .pending: 0
            case let .active(playhead): playhead.progress
        }
    }
}
