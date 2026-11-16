import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class OfflineRendererTests: XCTestCase {
    func testSynthEngineDemoRendersWithUsefulLevelAndHeadroom() {
        let audio = OfflineRenderer.render(
            song: WavetableDemoSong.make(),
            options: OfflineRenderOptions(sampleRate: 11_025, maxSeconds: 30)
        )
        let peak = audio.map { abs($0) }.max() ?? 0
        let rms = sqrt(audio.reduce(Float(0)) { $0 + ($1 * $1) } / Float(max(1, audio.count)))

        XCTAssertGreaterThan(audio.count, 200_000)
        XCTAssertTrue(audio.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms, 0.015)
        XCTAssertGreaterThan(peak, 0.08)
        XCTAssertLessThan(peak, 0.95)
    }

    func testPercussiveChipDemoRendersWithUsefulLevelAndHeadroom() {
        let audio = OfflineRenderer.render(
            song: PercussiveChipDemoSong.make(),
            options: OfflineRenderOptions(sampleRate: 11_025, maxSeconds: 30)
        )
        let peak = audio.map { abs($0) }.max() ?? 0
        let rms = sqrt(audio.reduce(Float(0)) { $0 + ($1 * $1) } / Float(max(1, audio.count)))

        XCTAssertGreaterThan(audio.count, 200_000)
        XCTAssertTrue(audio.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms, 0.02)
        XCTAssertGreaterThan(peak, 0.1)
        XCTAssertLessThan(peak, 0.95)
    }

    func testHybridTransientDemoRendersWithUsefulLevelAndHeadroom() throws {
        var attacks: [HybridDemoAttackRole: WavetableAttack] = [:]
        for (index, role) in HybridDemoAttackRole.allCases.enumerated() {
            let frames = (0..<512).map { frame in
                let phase = (Double(frame + index) / 32) * Double.pi * 2
                let envelope = exp(-Double(frame) / 180)
                return Float(sin(phase) * envelope * 0.72)
            }
            attacks[role] = WavetableAttack(
                name: role.rawValue,
                metadata: SampleMetadata(frameCount: frames.count, sampleRate: 11_025, channelCount: 1),
                frames: frames,
                rootNote: Note(.c, octave: 4),
                level: 0.8,
                crossfadeCycles: 1
            )
        }
        let bank = try XCTUnwrap(HybridDemoAttackBank(attacks: attacks))
        let audio = OfflineRenderer.render(
            song: HybridWavetableDemoSong.make(attacks: bank),
            options: OfflineRenderOptions(sampleRate: 11_025, maxSeconds: 30)
        )
        let peak = audio.map { abs($0) }.max() ?? 0
        let rms = sqrt(audio.reduce(Float(0)) { $0 + ($1 * $1) } / Float(max(1, audio.count)))

        XCTAssertGreaterThan(audio.count, 200_000)
        XCTAssertTrue(audio.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms, 0.015)
        XCTAssertGreaterThan(peak, 0.08)
        XCTAssertLessThan(peak, 0.95)
    }

    func testRendersWavetablePatternToNonSilentAudio() {
        var song = PaulincheSong()
        song.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 32)))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))

        XCTAssertFalse(audio.isEmpty)
        XCTAssertTrue(audio.contains { abs($0) > 0.01 })
    }

    func testWavetablePWMChangesRenderedAudio() {
        var staticSong = PaulincheSong()
        staticSong.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 32, duty: 0.5)))
        staticSong.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        // PWM needs a duty-swept bank to position into on the chip path.
        var modulatedInstrument = WavetableInstrument(name: "PWM", waveform: .pulse, frameCount: 8, frameSize: 32, duty: 0.5)
        modulatedInstrument.synthProgram.pwm.isEnabled = true
        modulatedInstrument.synthProgram.pwm.shape = .square
        modulatedInstrument.synthProgram.pwm.rate = 40
        modulatedInstrument.synthProgram.pwm.depth = 0.40
        var modulatedSong = staticSong
        modulatedSong.instruments[0] = .wavetable(modulatedInstrument)

        let staticAudio = OfflineRenderer.render(song: staticSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))
        let modulatedAudio = OfflineRenderer.render(song: modulatedSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))

        XCTAssertTrue(zip(staticAudio, modulatedAudio).contains { abs($0 - $1) > 0.01 })
    }

    func testWavetableFrameScanUsesLaterFrames() {
        let negative = Array(repeating: Float(-1), count: 16)
        let positive = Array(repeating: Float(1), count: 16)
        var instrument = WavetableInstrument(
            name: "Scan",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: negative + positive
        )
        instrument.synthProgram.frameScan.isEnabled = true
        instrument.synthProgram.frameScan.shape = .sine
        instrument.synthProgram.frameScan.rate = 10
        instrument.synthProgram.frameScan.depthFrames = 1
        var song = PaulincheSong()
        song.instruments.append(.wavetable(instrument))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))

        XCTAssertTrue(audio.contains { $0 > 0.01 })
        XCTAssertTrue(audio.contains { $0 < -0.01 })
    }

    func testWavetableAmplitudeEnvelopeDecaysPercussiveSound() {
        var instrument = WavetableEditor.generatedInstrument(name: "Perc", waveform: .pulse, frameSize: 32)
        instrument.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.05, sustain: 0)
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.wavetable(instrument))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 1_000, maxSeconds: 0.15))
        let earlyPeak = audio.prefix(20).map { abs($0) }.max() ?? 0
        let latePeak = audio.dropFirst(80).prefix(20).map { abs($0) }.max() ?? 0

        XCTAssertGreaterThan(earlyPeak, 0.05)
        XCTAssertLessThan(latePeak, earlyPeak * 0.25)
    }

    func testScannedNoiseBankAdvancesFramesOnTheTickGrid() {
        // Within one 50 Hz tick the latched frame loops bit-identically
        // (Paula semantics); after the frame scan advances, a different
        // random cycle plays — the scanned-noise-bank replacement for the
        // removed noise oscillator.
        let noiseInstrument = WavetableInstrument(
            name: "Scanned Noise",
            waveform: .custom,
            frameCount: 4,
            frameSize: 16,
            frames: WavetableEditor.noiseBankFrames(frameCount: 4, frameSize: 16, seed: 7),
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .saw, rate: 12.5, depthFrames: 3)
            )
        )
        var song = PaulincheSong(channelCount: 1)
        song.instruments.append(.wavetable(noiseInstrument))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.a, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 7_040, maxSeconds: 0.1))
        let period = 16
        let firstCycle = Array(audio.prefix(period))
        let secondCycle = Array(audio.dropFirst(period).prefix(period))
        // 176 = cycle 11: past the first 140.8-sample tick and past the
        // loop wrap that latches the newly scanned frame.
        let laterTickCycle = Array(audio.dropFirst(period * 11).prefix(period))
        let sameTickDifference = zip(firstCycle, secondCycle).map { abs($0 - $1) }.max() ?? 0
        let crossTickDifference = zip(firstCycle, laterTickCycle).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(laterTickCycle.count, period)
        XCTAssertEqual(sameTickDifference, 0, accuracy: 0.000_001)
        XCTAssertGreaterThan(crossTickDifference, 0.01)
    }

    func testRendersSamplePatternToNonSilentAudio() {
        let sample = SampleInstrument(
            name: "Click",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [1, -1, 1, -1],
            loop: SampleLoop(startFrame: 0, endFrame: 4)
        )
        var song = PaulincheSong()
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))

        XCTAssertFalse(audio.isEmpty)
        XCTAssertTrue(audio.contains { abs($0) > 0.01 })
    }

    func testSampleLoopIsClampedToAvailableFrames() {
        let sample = SampleInstrument(
            name: "Looped",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [0, 1, 1, 1],
            loop: SampleLoop(startFrame: 1, endFrame: 12)
        )
        var song = PaulincheSong()
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.2))

        XCTAssertTrue(audio.dropFirst(8).contains { abs($0) > 0.01 })
    }

    func testSampleStartOffsetBeginsPlaybackAtSelectedFrame() {
        let sample = SampleInstrument(
            name: "Offset",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [0, 0, 1, -1],
            startOffsetFrame: 2
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.1))

        XCTAssertEqual(Array(audio.prefix(2)), [0.25, -0.25])
    }

    func testNativePlaybackTreats900AsSampleStartAfterLaterOffset() {
        let song = Self.sampleOffsetMemorySong(playbackMode: .paulincheNative)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 100, maxSeconds: 0.1))
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 100)

        XCTAssertEqual(audio[0], 0.25, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames], -0.25, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames * 2], 0.25, accuracy: 0.0001)
    }

    func testMODCompatiblePlaybackLets900ReusePreviousSampleOffset() {
        let song = Self.sampleOffsetMemorySong(playbackMode: .modCompatible)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 100, maxSeconds: 0.1))
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 100)

        XCTAssertEqual(audio[0], 0.25, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames], -0.25, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames * 2], -0.25, accuracy: 0.0001)
    }

    func testSampleStartVarianceRandomizesTriggerOffset() {
        let sample = SampleInstrument(
            name: "VarStart",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [0, 1, 0, -1],
            variance: InstrumentVariance(startOffsetFrames: 3)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.01))

        XCTAssertEqual(audio.first, 0.25)
    }

    func testSampleVolumeVarianceRandomizesTriggerLevel() {
        let sample = SampleInstrument(
            name: "VarVolume",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [1, 1, 1, 1],
            variance: InstrumentVariance(volumePercent: 100)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.01))

        XCTAssertLessThan(audio.first ?? 0, 0.25)
        XCTAssertGreaterThan(audio.first ?? 0, 0.05)
    }

    func testSampleOutputLevelMultipliesVolumeVariance() {
        let fullLevelSample = SampleInstrument(
            name: "Full",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [1, 1, 1, 1],
            outputLevel: 1,
            variance: InstrumentVariance(volumePercent: 50)
        )
        let halfLevelSample = SampleInstrument(
            name: "Half",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [1, 1, 1, 1],
            outputLevel: 0.5,
            variance: InstrumentVariance(volumePercent: 50)
        )
        var fullSong = PaulincheSong(tempo: 125, speed: 1)
        fullSong.instruments.append(.sample(fullLevelSample))
        fullSong.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
        var halfSong = fullSong
        halfSong.instruments[0] = .sample(halfLevelSample)

        let fullAudio = OfflineRenderer.render(song: fullSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.01))
        let halfAudio = OfflineRenderer.render(song: halfSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.01))

        XCTAssertEqual(halfAudio.first ?? 0, (fullAudio.first ?? 0) * 0.5, accuracy: 0.0001)
    }

    func testWavetablePitchVarianceChangesRenderedAudio() {
        var drySong = PaulincheSong(tempo: 125, speed: 1)
        drySong.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Dry", waveform: .pulse, frameSize: 32)))
        drySong.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        var variedInstrument = WavetableEditor.generatedInstrument(name: "Varied", waveform: .pulse, frameSize: 32)
        variedInstrument.variance = InstrumentVariance(pitchCents: 1_200)
        var variedSong = drySong
        variedSong.instruments[0] = .wavetable(variedInstrument)

        let dryAudio = OfflineRenderer.render(song: drySong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.1))
        let variedAudio = OfflineRenderer.render(song: variedSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 0.1))

        XCTAssertTrue(zip(dryAudio, variedAudio).contains { abs($0 - $1) > 0.01 })
    }

    func testRowFrameCountMatchesProTrackerDefaultTiming() {
        let frames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 6, sampleRate: 44_100)

        XCTAssertEqual(frames, 5292)
    }

    func testFEffectChangesRenderedDuration() {
        var slowSong = PaulincheSong()
        slowSong.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 32)))
        slowSong.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "F", argument: 3)
        )

        var defaultSong = PaulincheSong()
        defaultSong.instruments = slowSong.instruments
        defaultSong.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let slowAudio = OfflineRenderer.render(song: slowSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 30))
        let defaultAudio = OfflineRenderer.render(song: defaultSong, options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 30))

        XCTAssertLessThan(slowAudio.count, defaultAudio.count)
    }

    func testFEffectSpeedChangeAppliesToCurrentRow() {
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.patterns[0].rows[30].cells[1] = PatternCell(effect: EffectCommand(code: "F", argument: 0x02))

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 1_000, maxSeconds: 10))

        XCTAssertEqual(audio.count, 4_960)
    }

    func testImportedXMSampleUsesFastTrackerC4Rate() {
        let sample = SampleInstrument(
            name: "XM Pulse",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 8_363, channelCount: 1),
            frames: [1, -1],
            source: SampleSource(kind: .importedXM),
            loop: SampleLoop(startFrame: 0, endFrame: 2)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 8_363, maxSeconds: 0.1))

        XCTAssertEqual(Array(audio.prefix(4)), [0.25, -0.25, 0.25, -0.25])
    }

    func testImportedMODSampleUsesAmigaPeriodWhenAvailable() {
        let sample = SampleInstrument(
            name: "MOD Pulse",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 16_574, channelCount: 1),
            frames: [1, -1],
            source: SampleSource(kind: .importedMOD),
            loop: SampleLoop(startFrame: 0, endFrame: 2)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            amigaPeriod: 428
        )

        let c3PALRate = 7_093_789.2 / (2.0 * 428.0)
        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: c3PALRate, maxSeconds: 0.1))

        XCTAssertEqual(Array(audio.prefix(4)), [0.25, -0.25, 0.25, -0.25])
    }

    func testEDNoteDelayStartsSampleInsideRow() {
        let sample = SampleInstrument(
            name: "Gate",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            source: SampleSource(kind: .importedXM),
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 4)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "E", argument: 0xd2)
        )

        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 1_000, maxSeconds: 0.2))

        XCTAssertTrue(audio.prefix(35).allSatisfy { abs($0) < 0.001 })
        XCTAssertTrue(audio.dropFirst(40).prefix(10).contains { abs($0) > 0.1 })
    }

    func testVolumeEffectWithoutNoteUpdatesRunningVoice() {
        let sample = SampleInstrument(
            name: "Gate",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            source: SampleSource(kind: .importedXM),
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
        song.patterns[0].rows[1].cells[0] = PatternCell(effect: EffectCommand(code: "C", argument: 0))

        let firstRowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 1, sampleRate: 1_000)
        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 1_000, maxSeconds: 0.1))

        XCTAssertTrue(audio.prefix(firstRowFrames).contains { abs($0) > 0.1 })
        XCTAssertTrue(audio.dropFirst(firstRowFrames).prefix(firstRowFrames).allSatisfy { abs($0) < 0.001 })
    }

    func testInstrumentWithoutNoteRefreshesMODChannelVolumeWithoutRetriggering() {
        let sample = SampleInstrument(
            name: "Gate",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            source: SampleSource(kind: .importedMOD),
            defaultVolume: 64,
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 4)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 3),
            instrument: 0,
            effect: EffectCommand(code: "A", argument: 0x0f),
            amigaPeriod: 428
        )
        song.patterns[0].rows[1].cells[0] = PatternCell(
            instrument: 0,
            effect: EffectCommand(code: "A", argument: 0x0f)
        )

        let sampleRate = 1_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 4, sampleRate: sampleRate)
        let tickFrames = max(1, rowFrames / 4)
        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.2))

        let endOfFirstRowPeak = audio.dropFirst(rowFrames - tickFrames).prefix(tickFrames).map { abs($0) }.max() ?? 0
        let startOfSecondRowPeak = audio.dropFirst(rowFrames).prefix(tickFrames).map { abs($0) }.max() ?? 0

        XCTAssertLessThan(endOfFirstRowPeak, 0.08)
        XCTAssertGreaterThan(startOfSecondRowPeak, 0.2)
    }

    func testMODVolumeSlideEffectChangesRunningVoiceOnTicks() {
        let sample = SampleInstrument(
            name: "Gate",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            source: SampleSource(kind: .importedMOD),
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 4)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "A", argument: 0x0f),
            amigaPeriod: 428
        )

        let sampleRate = 1_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 4, sampleRate: sampleRate)
        let tickFrames = max(1, rowFrames / 4)
        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.1))

        let firstTickPeak = audio.prefix(tickFrames).map { abs($0) }.max() ?? 0
        let finalTickPeak = audio.dropFirst(tickFrames * 3).prefix(tickFrames).map { abs($0) }.max() ?? 0

        XCTAssertGreaterThan(firstTickPeak, 0.2)
        XCTAssertLessThan(finalTickPeak, 0.08)
    }

    func testMODArpeggioChangesPitchAcrossTicks() {
        let frames = (0..<64).map { index in
            Float(sin((Double(index) / 64.0) * Double.pi * 2.0))
        }
        let sample = SampleInstrument(
            name: "Sine",
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: 8_363, channelCount: 1),
            frames: frames,
            source: SampleSource(kind: .importedMOD),
            loop: SampleLoop(startFrame: 0, endFrame: frames.count)
        )
        var song = PaulincheSong(tempo: 125, speed: 3)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 3),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "0", argument: 0x0c),
            amigaPeriod: 428
        )

        let sampleRate = 7_093_789.2 / (2.0 * 428.0)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 3, sampleRate: sampleRate)
        let tickFrames = max(1, rowFrames / 3)
        let audio = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.1))

        let firstTickCrossings = zeroCrossings(Array(audio.prefix(tickFrames)))
        let finalTickCrossings = zeroCrossings(Array(audio.dropFirst(tickFrames * 2).prefix(tickFrames)))

        XCTAssertGreaterThan(finalTickCrossings, firstTickCrossings + 3)
    }

    private func zeroCrossings(_ samples: [Float]) -> Int {
        zip(samples, samples.dropFirst()).filter { previous, next in
            (previous < 0 && next >= 0) || (previous >= 0 && next < 0)
        }.count
    }

    private static func sampleOffsetMemorySong(playbackMode: SongPlaybackMode) -> PaulincheSong {
        let laterOffset = 0x54 * EffectCommand.sampleOffsetQuantumFrames
        var frames = Array(repeating: Float(0), count: laterOffset + 4)
        frames[0] = 1
        frames[laterOffset] = -1
        let sample = SampleInstrument(
            name: "Offset Probe",
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: 100, channelCount: 1),
            frames: frames,
            rootNote: Note(.c, octave: 4)
        )
        var first = Pattern(id: 0, rowCount: 1, channelCount: 1)
        first.rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "9", argument: 0)
        )
        var second = Pattern(id: 1, rowCount: 1, channelCount: 1)
        second.rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64,
            effect: EffectCommand(code: "9", argument: 0x54)
        )
        return PaulincheSong(
            title: "Offset Memory",
            channelCount: 1,
            tempo: 125,
            speed: 1,
            playbackMode: playbackMode,
            orders: [
                OrderEntry(patternID: 0),
                OrderEntry(patternID: 1),
                OrderEntry(patternID: 0)
            ],
            patterns: [first, second],
            instruments: [.sample(sample)]
        )
    }
}
