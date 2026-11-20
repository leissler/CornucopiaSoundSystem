import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class RealtimeSongRendererTests: XCTestCase {
    func testPatternTimbreMatchesOfflineAcrossNoteOnlyTriggersAndRepeatedPatterns() {
        var song = PaulincheSong(speed: 5, groove: [5, 6],
            orders: [OrderEntry(patternID: 0), OrderEntry(patternID: 0)],
            patterns: [Pattern(id: 0, rowCount: 16)])
        song.instruments = [.wavetable(WavetableInstrument(name: "Pattern ride", frameCount: 32, frameSize: 32,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .triangle, rate: 0.3125, depthFrames: 31),
                amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.04, decay: 0.12, sustain: 0.5),
                timbreClock: .pattern
            )))]
        for row in [0, 3, 8, 11] {
            song.patterns[0].rows[row].cells[0] = PatternCell(
                note: Note(.c, octave: 3), instrument: row % 2 == 0 ? 0 : nil, volume: 48
            )
        }
        let offline = OfflineRenderer.render(song: song, options: OfflineRenderOptions(sampleRate: 2_000, maxSeconds: 4))
        let realtime = RealtimeSongRenderer(song: song, sampleRate: 2_000).render(frames: offline.count)
        XCTAssertEqual(realtime, offline)
    }

    func testInstrumentOnlyRowSelectsFutureInstrumentWithoutRetriggeringCurrentVoice() {
        let sampleRate = 100.0
        let negative = SampleInstrument(
            name: "Negative",
            metadata: SampleMetadata(frameCount: 1, sampleRate: sampleRate, channelCount: 1),
            frames: [-1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        let positive = SampleInstrument(
            name: "Positive",
            metadata: SampleMetadata(frameCount: 1, sampleRate: sampleRate, channelCount: 1),
            frames: [1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments = [.sample(negative), .sample(positive)]
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )
        song.patterns[0].rows[1].cells[0] = PatternCell(instrument: 1)
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.c, octave: 4))

        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.08)
        )
        let realtimeRenderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        let realtime = realtimeRenderer.render(frames: rowFrames * 3)

        XCTAssertEqual(realtime, Array(offline.prefix(realtime.count)))
        XCTAssertTrue(realtime[0..<(rowFrames * 2)].allSatisfy { $0 < 0 })
        XCTAssertTrue(realtime[(rowFrames * 2)..<(rowFrames * 3)].allSatisfy { $0 > 0 })

        let midPatternRenderer = RealtimeSongRenderer(
            song: song,
            sampleRate: sampleRate,
            startRow: 2
        )
        XCTAssertGreaterThan(midPatternRenderer.renderOne(), 0)
    }

    func testRealtimeAndOfflineWavetableRenderingStaySampleIdentical() {
        var instrument = WavetableSynthPreset.slowPWM.instrument(name: "Parity PWM")
        instrument.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0.02,
            decay: 0.12,
            sustain: 0.55,
            release: 0.08
        )
        instrument.synthProgram.vibrato = WavetablePitchModulation(
            isEnabled: true,
            shape: .sine,
            rate: 5,
            depthSemitones: 0.4,
            delayDuration: 0.08,
            fadeInDuration: 0.16
        )
        instrument.synthProgram.tremolo = WavetableTremoloModulation(
            isEnabled: true,
            shape: .triangle,
            rate: 4,
            depth: 0.35,
            delayDuration: 0.06,
            fadeInDuration: 0.12
        )
        instrument.synthProgram.frameScan = WavetableFrameScanModulation(
            isEnabled: true,
            shape: .triangle,
            rate: 1,
            depthFrames: 4,
            delayDuration: 0.04,
            fadeInDuration: 0.1
        )
        var song = PaulincheSong(channelCount: 4, tempo: 125, speed: 1)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 48)
        song.patterns[0].rows[2].cells[0] = PatternCell(effect: .noteCut())

        let sampleRate = 8_000.0
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.4)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: offline.count)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(realtime.count, offline.count)
        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
    }

    func testPatternAndInstrumentVibratoStayRealtimeOfflineIdentical() throws {
        let fixture = try XCTUnwrap(
            OCSPlayerParityFixtures.all().first {
                $0.id == "parity-11-pattern-wavetable-vibrato"
            }
        )
        let sampleRate = 8_000.0
        let offline = OfflineRenderer.render(
            song: fixture.song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 1.5)
        )
        let realtime = RealtimeSongRenderer(song: fixture.song, sampleRate: sampleRate)
            .render(frames: offline.count)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertTrue(offline.contains { abs($0) > 0.01 })
        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
    }

    func testRealtimeAndOfflineHybridHandoffStaySampleIdentical() {
        var instrument = WavetableInstrument(
            name: "Hybrid Parity",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: Array(repeating: 1, count: 32),
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, rate: 2, depthFrames: 1)
            )
        )
        instrument.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 800, sampleRate: 8_000, channelCount: 1),
            frames: Array(repeating: -1, count: 800),
            rootNote: Note(.c, octave: 4),
            level: 0.75,
            crossfadeCycles: 2
        )
        var song = PaulincheSong(channelCount: 4, tempo: 125, speed: 1)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )

        let sampleRate = 8_000.0
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.3)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: offline.count)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        XCTAssertLessThan(offline.first ?? 0, 0)
        XCTAssertGreaterThan(offline.dropFirst(1_000).prefix(100).max() ?? 0, 0)
    }

    func testSequenceWithHybridHandoffAndSyncedBankStaysSampleIdentical() {
        var instrument = WavetableInstrument(
            name: "Hybrid Parity",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: Array(repeating: 1, count: 32),
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, rate: 2, depthFrames: 1)
            )
        )
        instrument.synthProgram.stepSequence = .init(isEnabled: true, ticksPerStep: 2, loopStart: 1,
            steps: [.init(id: 0, pitch: -12, volume: 0), .init(id: 1, pitch: 7, volume: 32), .init(id: 2, pitch: 12, volume: 64)])
        instrument.synthProgram.frameScan.beatSyncPeriod = 2
        instrument.synthProgram.timbreClock = .pattern
        instrument.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 800, sampleRate: 8_000, channelCount: 1),
            frames: Array(repeating: -1, count: 800),
            rootNote: Note(.c, octave: 4),
            level: 0.75,
            crossfadeCycles: 2
        )
        var song = PaulincheSong(channelCount: 4, tempo: 125, speed: 1)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )

        let sampleRate = 8_000.0
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 0.3)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: offline.count)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        XCTAssertLessThan(offline.first ?? 0, 0)
        XCTAssertEqual(offline[850], 0, accuracy: 0.001, "Sequence starts at the body, not at the PCM note-on")
        XCTAssertGreaterThan(offline.dropFirst(1_150).prefix(100).max() ?? 0, 0)
    }

    func testNativeNoteOffRunsWavetableReleaseAndMatchesOfflineRenderer() {
        var instrument = WavetableEditor.generatedInstrument(
            name: "Native Release",
            waveform: .pulse,
            frameSize: 64
        )
        instrument.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0,
            sustain: 1,
            release: 0.08
        )
        var song = PaulincheSong(channelCount: 4, tempo: 125, speed: 1)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )
        song.patterns[0].rows[1].cells[0].effect = .nativeNoteOff(releaseSeconds: 0.08)

        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        let frameCount = rowFrames * 7
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(
                sampleRate: sampleRate,
                maxSeconds: Double(frameCount) / sampleRate
            )
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
            .render(frames: frameCount)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0
        let peaks = (0..<7).map { row in
            offline.dropFirst(row * rowFrames).prefix(rowFrames).map { abs($0) }.max() ?? 0
        }

        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        XCTAssertGreaterThan(peaks[1], peaks[2])
        XCTAssertGreaterThan(peaks[2], peaks[3])
        XCTAssertGreaterThan(peaks[3], peaks[4])
        XCTAssertLessThan(peaks[5], 0.000_001)
    }

    func testBeatSyncedModulatorsStayRealtimeOfflineIdentical() {
        var instrument = WavetableSynthPreset.slowPWM.instrument(name: "Synced PWM")
        instrument.synthProgram.pwm.beatSyncPeriod = 1
        instrument.synthProgram.vibrato.isEnabled = true
        instrument.synthProgram.vibrato.beatSyncPeriod = 0.25
        var song = PaulincheSong(channelCount: 4, tempo: 125, speed: 6)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 48)
        // A second trigger off the anchor grid exercises the Stufe-2 loop
        // anchor seed in both renderers.
        song.patterns[0].rows[8].cells[1] = PatternCell(note: Note(.e, octave: 3), instrument: 0, volume: 40)

        let sampleRate = 8_000.0
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 1.4)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: offline.count)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertTrue(offline.contains { abs($0) > 0.01 })
        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
    }

    func testNativeWavetableTonePortamentoGlidesGradually() throws {
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.instruments = [
            .wavetable(WavetableEditor.generatedInstrument(name: "Triangle Glide", waveform: .triangle, frameSize: 128)),
        ]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0, volume: 64)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: sampleRate)
        let frameCount = rowFrames * 17
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: Double(frameCount) / sampleRate)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: frameCount)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        XCTAssertEqual(song.patterns[0].rows[16].cells[0].effect?.code, EffectCommand.preciseTonePortamentoCode)
        XCTAssertEqual(song.patterns[0].rows[16].cells[0].effect?.argument, 0)
        XCTAssertLessThan(estimatedFrequency(in: offline, row: 1, rowFrames: rowFrames, sampleRate: sampleRate), 100)
        XCTAssertGreaterThan(estimatedFrequency(in: offline, row: 15, rowFrames: rowFrames, sampleRate: sampleRate), 200)
    }

    func testDelayedShallowGlideUsesTheWholeAvailableSpan() throws {
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.instruments = [
            .wavetable(WavetableEditor.generatedInstrument(name: "Shallow Glide", waveform: .triangle, frameSize: 128)),
        ]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 5), instrument: 0, volume: 64)
        song.patterns[0].rows[18].cells[0] = PatternCell(note: Note(.aSharp, octave: 4), instrument: 0, volume: 64)
        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: sampleRate)
        let frameCount = rowFrames * 19
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: Double(frameCount) / sampleRate)
        )
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: frameCount)
        let maximumDifference = zip(offline, realtime).map { abs($0 - $1) }.max() ?? 0

        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        let held = estimatedFrequency(in: offline, row: 7, rowFrames: rowFrames, sampleRate: sampleRate)
        let early = estimatedFrequency(in: offline, row: 9, rowFrames: rowFrames, sampleRate: sampleRate)
        let middle = estimatedFrequency(in: offline, row: 13, rowFrames: rowFrames, sampleRate: sampleRate)
        let late = estimatedFrequency(in: offline, row: 17, rowFrames: rowFrames, sampleRate: sampleRate)
        XCTAssertGreaterThan(held, early)
        XCTAssertGreaterThan(early, middle)
        XCTAssertGreaterThan(middle, late)
        XCTAssertGreaterThan(early, 490, "The glide must not reach A#4 in its first rows")
    }

    func testGlideArrivalPolicyControlsSampleRetrigger() throws {
        let sampleRate = 8_000.0
        let sample = SampleInstrument(
            name: "One Shot",
            metadata: SampleMetadata(frameCount: 1, sampleRate: sampleRate, channelCount: 1),
            frames: [1]
        )

        func arrivalPeak(_ arrival: PatternGlideArrival) throws -> Float {
            var song = PaulincheSong(tempo: 125, speed: 6)
            song.instruments = [.sample(sample)]
            song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0, volume: 64)
            song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
            let plan = try PatternCompositionTools.plan(
                .glideToNextNote(arrival: arrival),
                in: song,
                from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
            )
            XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

            let rowFrames = OfflineRenderer.rowFrameCount(
                tempo: song.tempo,
                speed: song.speed,
                sampleRate: sampleRate
            )
            let audio = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: rowFrames * 5)
            return audio.dropFirst(rowFrames * 4).map { abs($0) }.max() ?? 0
        }

        XCTAssertLessThan(try arrivalPeak(.legato), 0.001)
        XCTAssertGreaterThan(try arrivalPeak(.retrigger), 0.1)
    }

    func testLegatoTieLandsOnTickZeroWithoutRetrigger() throws {
        let sampleRate = 44_100.0
        let oneShot = SampleInstrument(
            name: "One Shot",
            metadata: SampleMetadata(frameCount: 1, sampleRate: sampleRate, channelCount: 1),
            frames: [1]
        )
        let cycle = (0..<64).map { Float(sin(2 * Double.pi * Double($0) / 64)) }
        let loop = SampleInstrument(
            name: "Sine Loop",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 16_574, channelCount: 1),
            frames: cycle,
            loop: SampleLoop(startFrame: 0, endFrame: 64)
        )

        func song(_ instrument: SampleInstrument, effect: EffectCommand) -> PaulincheSong {
            var song = PaulincheSong(tempo: 125, speed: 6)
            song.instruments = [.sample(instrument)]
            song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 64)
            song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.c, octave: 4), effect: effect)
            return song
        }
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 6, sampleRate: sampleRate)
        let tickFrames = rowFrames / 6

        let tiedOneShot = RealtimeSongRenderer(song: song(oneShot, effect: .legato()), sampleRate: sampleRate)
            .render(frames: rowFrames * 5)
        XCTAssertLessThan(tiedOneShot.dropFirst(rowFrames * 4).map { abs($0) }.max() ?? 1, 0.001, "a tie must not retrigger")

        func firstTickFrequency(_ audio: [Float]) -> Double {
            estimatedFrequency(in: Array(audio[(rowFrames * 4)..<(rowFrames * 4 + tickFrames)]), row: 0,
                               rowFrames: tickFrames, sampleRate: sampleRate)
        }
        let tied = RealtimeSongRenderer(song: song(loop, effect: .legato()), sampleRate: sampleRate).render(frames: rowFrames * 5)
        let glided = RealtimeSongRenderer(song: song(loop, effect: .preciseTonePortamento(rate: 4096)), sampleRate: sampleRate)
            .render(frames: rowFrames * 5)
        let target = 16_574.0 / 64
        XCTAssertEqual(firstTickFrequency(tied), target, accuracy: target * 0.12, "the tie sounds the new pitch on tick 0")
        XCTAssertLessThan(firstTickFrequency(glided), target * 0.7, "tone portamento still waits for tick 1")

        let offline = OfflineRenderer.render(song: song(loop, effect: .legato()), options: OfflineRenderOptions(sampleRate: sampleRate, maxSeconds: 1))
        XCTAssertEqual(firstTickFrequency(offline), target, accuracy: target * 0.12)
    }

    func testRhythmicGateRecipeAlternatesAndRestoresRunningVoice() throws {
        let sampleRate = 1_000.0
        let sample = SampleInstrument(
            name: "Gate Loop",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments = [.sample(sample)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(steps: [true, false])),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<4)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        let audio = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: rowFrames * 5)
        let peaks = (0..<5).map { row in
            audio.dropFirst(row * rowFrames).prefix(rowFrames).map { abs($0) }.max() ?? 0
        }

        XCTAssertGreaterThan(peaks[0], 0.2)
        XCTAssertLessThan(peaks[1], 0.001)
        XCTAssertGreaterThan(peaks[2], 0.2)
        XCTAssertLessThan(peaks[3], 0.001)
        XCTAssertGreaterThan(peaks[4], 0.2)
    }

    func testRhythmicGateCanStartAfterHeldVoice() throws {
        let sampleRate = 1_000.0
        let sample = SampleInstrument(
            name: "Delayed Gate Loop",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments = [.sample(sample)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(steps: [true, false])),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0),
            scope: .selectedRows(2..<6)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        let audio = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: rowFrames * 7)
        let peaks = (0..<7).map { row in
            audio.dropFirst(row * rowFrames).prefix(rowFrames).map { abs($0) }.max() ?? 0
        }

        XCTAssertGreaterThan(peaks[0], 0.2)
        XCTAssertGreaterThan(peaks[1], 0.2)
        XCTAssertGreaterThan(peaks[2], 0.2)
        XCTAssertLessThan(peaks[3], 0.001)
        XCTAssertGreaterThan(peaks[4], 0.2)
        XCTAssertLessThan(peaks[5], 0.001)
        XCTAssertGreaterThan(peaks[6], 0.2)
    }

    func testFastRhythmicGateSubdividesRowsAndMatchesOfflineRenderer() throws {
        let sampleRate = 1_000.0
        let sample = SampleInstrument(
            name: "Fast Gate Loop",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_363, channelCount: 1),
            frames: [1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.instruments = [.sample(sample)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(
                steps: [true, false],
                rate: .triple
            )),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<2)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))

        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        let frameCount = rowFrames * 3
        let realtime = RealtimeSongRenderer(song: song, sampleRate: sampleRate).render(frames: frameCount)
        let offline = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(
                sampleRate: sampleRate,
                maxSeconds: Double(frameCount) / sampleRate
            )
        )
        let maximumDifference = zip(realtime, offline).map { abs($0 - $1) }.max() ?? 0
        let tickFrames = rowFrames / song.speed
        let tickPeaks = (0..<18).map { tick in
            realtime.dropFirst(tick * tickFrames).prefix(tickFrames).map { abs($0) }.max() ?? 0
        }

        XCTAssertEqual(realtime.count, frameCount)
        XCTAssertEqual(offline.count, frameCount)
        XCTAssertEqual(maximumDifference, 0, accuracy: 0.000_001)
        for tick in [0, 1, 4, 5, 8, 9, 12, 13, 14, 15, 16, 17] {
            XCTAssertGreaterThan(tickPeaks[tick], 0.2, "tick \(tick)")
        }
        for tick in [2, 3, 6, 7, 10, 11] {
            XCTAssertLessThan(tickPeaks[tick], 0.001, "tick \(tick)")
        }
    }

    func testRendersNonSilentAudioWithoutPrerenderingSong() {
        var song = PaulincheSong()
        song.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 32)))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000)
        let audio = renderer.render(frames: 512)

        XCTAssertTrue(audio.contains { abs($0) > 0.01 })
        XCTAssertGreaterThan(renderer.levels[0], 0)
        XCTAssertEqual(renderer.activeTones, [
            RealtimePlaybackTone(channel: 0, midiNote: Note(.c, octave: 4).midiNote, instrumentIndex: 0),
        ])
    }

    func testChannelMeterReportsPeakOnlyForCurrentRenderInterval() {
        var song = PaulincheSong()
        let sample = SampleInstrument(
            name: "Transient",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1),
            frames: [1]
        )
        song.instruments = [.sample(sample)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 44_100)
        _ = renderer.render(frames: 512)

        XCTAssertGreaterThan(renderer.levels[0], 0.8)

        _ = renderer.render(frames: 512)

        XCTAssertLessThan(renderer.levels[0], 0.001)
    }

    func testOrderRepeatCountReplaysPatternBeforeAdvancing() {
        var song = PaulincheSong()
        song.orders = [
            OrderEntry(patternID: Pattern.defaultID, repeatCount: 2),
            OrderEntry(patternID: Pattern.defaultID, repeatCount: 1),
        ]
        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: sampleRate)
        let rowCount = song.patterns[0].rows.count

        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        // One full pattern length in: order 0's repeat means the play head is back
        // at the top of order 0, not on order 1.
        _ = renderer.render(frames: rowFrames * rowCount)
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 0, row: 0))
        // A second full pattern length exhausts the repeat and advances to order 1.
        _ = renderer.render(frames: rowFrames * rowCount)
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 1, row: 0))
    }

    func testLivePlaybackRangeChangeKeepsPositionAndLoopsCurrentPattern() {
        var song = PaulincheSong()
        song.orders.append(OrderEntry(patternID: Pattern.defaultID))
        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: sampleRate)
        let rowCount = song.patterns[0].rows.count

        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        _ = renderer.render(frames: rowFrames * 3 + rowFrames / 2)
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 0, row: 3))

        renderer.setPlaybackRange(startOrder: 0, endOrderExclusive: 1)
        renderer.setLoopMode(.arrangement)
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 0, row: 3))

        _ = renderer.render(frames: rowFrames * (rowCount - 3))
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 0, row: 0))
        XCTAssertFalse(renderer.isFinished)

        renderer.setPlaybackRange(startOrder: 0, endOrderExclusive: nil)
        renderer.setLoopMode(.off)
        _ = renderer.render(frames: rowFrames * rowCount)
        XCTAssertEqual(renderer.position, PlaybackPosition(order: 1, row: 0))
    }

    func testRowProgressTracksFramesWithinRow() {
        let song = PaulincheSong()
        let sampleRate = 8_000.0
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: sampleRate)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        XCTAssertEqual(renderer.rowProgress, 0)

        _ = renderer.render(frames: rowFrames / 2)
        XCTAssertEqual(renderer.rowProgress, 0.5, accuracy: 0.01)
        XCTAssertEqual(renderer.position.row, 0)

        _ = renderer.render(frames: rowFrames / 2 + rowFrames / 4)
        XCTAssertEqual(renderer.rowProgress, 0.25, accuracy: 0.01)
        XCTAssertEqual(renderer.position.row, 1)
    }

    func testStereoRendererUsesClassicAmigaChannelSeparation() {
        var song = stereoProbeSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, stereoSeparation: 1.0)
        let sample = renderer.renderStereoOne()

        XCTAssertGreaterThan(abs(sample.left), 0.2)
        XCTAssertLessThan(abs(sample.right), 0.001)
    }

    func testStereoRendererCanCollapseToMono() {
        var song = stereoProbeSong()
        song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, stereoSeparation: 0.0)
        let sample = renderer.renderStereoOne()

        XCTAssertEqual(abs(sample.left), 0.125, accuracy: 0.0001)
        XCTAssertEqual(sample.left, sample.right, accuracy: 0.0001)
    }

    func testFullScaleSquareFixtureReachesTheHostMixBoundaries() throws {
        let fixture = try XCTUnwrap(
            OCSPlayerParityFixtures.all().first { $0.id == "parity-10-full-scale-square-sum" }
        )

        let hardStereo = RealtimeSongRenderer(
            song: fixture.song,
            sampleRate: 8_000,
            stereoSeparation: 1
        ).renderStereoOne()
        XCTAssertEqual(abs(hardStereo.left), 0.5, accuracy: 0.0001)
        XCTAssertEqual(abs(hardStereo.right), 0.5, accuracy: 0.0001)

        let mono = RealtimeSongRenderer(
            song: fixture.song,
            sampleRate: 8_000,
            stereoSeparation: 0
        ).renderStereoOne()
        XCTAssertEqual(abs(mono.left), 0.5, accuracy: 0.0001)
        XCTAssertEqual(abs(mono.right), 0.5, accuracy: 0.0001)
    }

    func testMutedChannelDoesNotContributeToRealtimeOutput() {
        var song = stereoProbeSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, mutedChannels: [0])
        let sample = renderer.renderStereoOne()

        XCTAssertLessThan(abs(sample.left), 0.001)
        XCTAssertLessThan(abs(sample.right), 0.001)
        XCTAssertLessThan(renderer.levels[0], 0.001)
        XCTAssertTrue(renderer.activeTones.isEmpty)
    }

    func testSoloedChannelsGateOtherRealtimeChannels() {
        var song = stereoProbeSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, soloedChannels: [1])
        let sample = renderer.renderStereoOne()

        XCTAssertLessThan(abs(sample.left), 0.001)
        XCTAssertLessThan(abs(sample.right), 0.001)
        XCTAssertLessThan(renderer.levels[0], 0.001)
    }

    func testPositionAdvancesByRows() {
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse, frameSize: 32)))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100)
        _ = renderer.render(frames: 3)

        XCTAssertEqual(renderer.position.row, 1)
    }

    func testPlaybackRangeStartsAtSelectedOrderAndStopsAtRangeEnd() {
        let song = twoSingleRowPatternSong()
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, startOrder: 1, endOrderExclusive: 2)

        XCTAssertEqual(renderer.position.order, 1)
        _ = renderer.render(frames: 4)

        XCTAssertTrue(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 2)
    }

    func testPlaybackCanStartAtAnArbitraryRowAndClampsToPattern() {
        let song = PaulincheSong()

        let selected = RealtimeSongRenderer(song: song, sampleRate: 100, startRow: 23)
        let beyondEnd = RealtimeSongRenderer(song: song, sampleRate: 100, startRow: 999)

        XCTAssertEqual(selected.position, PlaybackPosition(order: 0, row: 23))
        XCTAssertEqual(beyondEnd.position, PlaybackPosition(order: 0, row: PaulincheConstants.defaultPatternRows - 1))
    }

    func testPlaybackStartedMidPatternKeepsGroovePhase() {
        let song = PaulincheSong(tempo: 125, speed: 6, groove: [7, 5])
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, startRow: 1)

        // Groove row 1 uses five PAL ticks = 0.1 seconds = 10 frames here.
        _ = renderer.render(frames: 9)
        XCTAssertEqual(renderer.position.row, 1)
        _ = renderer.render(frames: 1)
        XCTAssertEqual(renderer.position.row, 2)
    }

    func testLoopedPlaybackRangeReturnsToSelectedOrder() {
        let song = twoSingleRowPatternSong()
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, startOrder: 1, endOrderExclusive: 2, loopMode: .arrangement)

        _ = renderer.render(frames: 4)

        XCTAssertFalse(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 1)
        XCTAssertEqual(renderer.position.row, 0)
    }

    func testPatternLoopStaysOnCurrentOrderWithoutAdvancing() {
        let song = twoSingleRowPatternSong()
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, startOrder: 0, loopMode: .pattern)

        _ = renderer.render(frames: 12)

        XCTAssertFalse(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 0)
        XCTAssertEqual(renderer.position.row, 0)
    }

    func testLoopModeSwitchedOnMidPlaybackTakesEffect() {
        let song = twoSingleRowPatternSong()
        let rowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: 100
        )
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, startOrder: 0, loopMode: .off)

        _ = renderer.render(frames: rowFrames / 2)
        renderer.setLoopMode(.pattern)
        _ = renderer.render(frames: rowFrames - rowFrames / 2)

        XCTAssertFalse(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 0)
        XCTAssertEqual(renderer.position.row, 0)

        _ = renderer.render(frames: rowFrames / 2)
        renderer.setLoopMode(.arrangement)
        _ = renderer.render(frames: rowFrames - rowFrames / 2)

        XCTAssertFalse(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 1)
        XCTAssertEqual(renderer.position.row, 0)

        _ = renderer.render(frames: rowFrames / 2)
        renderer.setLoopMode(.off)
        _ = renderer.render(frames: rowFrames - rowFrames / 2)

        XCTAssertTrue(renderer.isFinished)
    }

    func testLoopedWholeSongReturnsToStartAfterFullPattern() {
        let song = PaulincheSong(tempo: 125, speed: 1)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100, loopMode: .arrangement)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 100)

        _ = renderer.render(frames: rowFrames * PaulincheConstants.defaultPatternRows)

        XCTAssertFalse(renderer.isFinished)
        XCTAssertEqual(renderer.position.order, 0)
        XCTAssertEqual(renderer.position.row, 0)
    }

    func testLiveSongUpdateIsHeardOnNextLoopPass() {
        var song = PaulincheSong(tempo: 125, speed: 1)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, loopMode: .arrangement)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 8_000)

        _ = renderer.render(frames: rowFrames)

        song.instruments.append(.sample(Self.clickSample()))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
        renderer.updateSong(song)

        let audio = renderer.render(frames: rowFrames * PaulincheConstants.defaultPatternRows)

        XCTAssertTrue(audio.contains { abs($0) > 0.01 })
    }

    func testLiveSongUpdateChangesTimingFromNextRow() {
        var song = PaulincheSong(tempo: 125, speed: 2)
        let sampleRate = 1_000.0
        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        let originalRowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )

        _ = renderer.render(frames: originalRowFrames / 2)
        song.tempo = 250
        song.speed = 1
        renderer.updateSong(song)

        let updatedRowFrames = OfflineRenderer.rowFrameCount(
            tempo: song.tempo,
            speed: song.speed,
            sampleRate: sampleRate
        )
        _ = renderer.render(frames: originalRowFrames / 2 + updatedRowFrames)

        XCTAssertEqual(renderer.position, PlaybackPosition(order: 0, row: 2))
    }

    func testLiveInstrumentUpdateChangesActiveVoice() {
        let sample = SampleInstrument(
            name: "Held",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_000, channelCount: 1),
            frames: [1],
            outputLevel: 1,
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000, loopMode: .arrangement)

        let before = renderer.render(frames: 8).map { abs($0) }.max() ?? 0
        guard case var .sample(updatedSample) = song.instruments[0] else {
            XCTFail("Expected sample instrument")
            return
        }
        updatedSample.outputLevel = 0
        song.instruments[0] = .sample(updatedSample)
        renderer.updateSong(song)
        let after = renderer.render(frames: 8).map { abs($0) }.max() ?? 0

        XCTAssertGreaterThan(before, 0.2)
        XCTAssertLessThan(after, 0.001)
    }

    func testFEffectSpeedChangeAppliesToCurrentRow() {
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.patterns[0].rows[30].cells[1] = PatternCell(effect: EffectCommand(code: "F", argument: 0x02))

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 1_000)
        _ = renderer.render(frames: 3_640)

        XCTAssertEqual(renderer.position.row, 31)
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

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000)
        let audio = renderer.render(frames: 24)

        XCTAssertTrue(audio.dropFirst(8).contains { abs($0) > 0.01 })
    }

    func testSampleStartOffsetBeginsRealtimePlaybackAtSelectedFrame() {
        let sample = SampleInstrument(
            name: "Offset",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_000, channelCount: 1),
            frames: [0, 0, 1, -1],
            startOffsetFrame: 2
        )
        var song = PaulincheSong(tempo: 125, speed: 1)
        song.instruments.append(.sample(sample))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000)
        let audio = renderer.render(frames: 2)

        XCTAssertEqual(audio, [0.25, -0.25])
    }

    func testNativeRealtimePlaybackTreats900AsSampleStartAfterLaterOffset() {
        let song = Self.sampleOffsetMemorySong(playbackMode: .paulincheNative)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 100)

        let audio = renderer.render(frames: rowFrames * 3)

        XCTAssertEqual(audio[0], 1, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames], -1, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames * 2], 1, accuracy: 0.0001)
    }

    func testMODCompatibleRealtimePlaybackLets900ReusePreviousSampleOffset() {
        let song = Self.sampleOffsetMemorySong(playbackMode: .modCompatible)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 100)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: song.tempo, speed: song.speed, sampleRate: 100)

        let audio = renderer.render(frames: rowFrames * 3)

        XCTAssertEqual(audio[0], 1, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames], -1, accuracy: 0.0001)
        XCTAssertEqual(audio[rowFrames * 2], -1, accuracy: 0.0001)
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

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 1_000)
        let beforeDelay = renderer.render(frames: 39)
        XCTAssertTrue(renderer.activeTones.isEmpty)
        let afterDelay = renderer.render(frames: 21)
        let audio = beforeDelay + afterDelay

        XCTAssertTrue(audio.prefix(35).allSatisfy { abs($0) < 0.001 })
        XCTAssertTrue(audio.dropFirst(40).contains { abs($0) > 0.1 })
        XCTAssertEqual(renderer.activeTones.first?.instrumentIndex, 0)
        XCTAssertEqual(renderer.activeTones.first?.midiNote, Note(.c, octave: 4).midiNote)
    }

    func testWavetableToneTelemetryEndsWithItsNaturalEnvelope() {
        var instrument = WavetableEditor.generatedInstrument(name: "Short", waveform: .pulse, frameSize: 32)
        instrument.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.06,
            sustain: 0,
            release: 0
        )
        var song = PaulincheSong(tempo: 125, speed: 6)
        song.instruments = [.wavetable(instrument)]
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )

        let renderer = RealtimeSongRenderer(song: song, sampleRate: 1_000)
        _ = renderer.render(frames: 20)
        XCTAssertEqual(renderer.activeTones.count, 1)

        _ = renderer.render(frames: 60)
        XCTAssertTrue(renderer.activeTones.isEmpty)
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
        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        let audio = renderer.render(frames: rowFrames)

        let firstTickPeak = audio.prefix(tickFrames).map { abs($0) }.max() ?? 0
        let finalTickPeak = audio.dropFirst(tickFrames * 3).prefix(tickFrames).map { abs($0) }.max() ?? 0

        XCTAssertGreaterThan(firstTickPeak, 0.2)
        XCTAssertLessThan(finalTickPeak, 0.08)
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
        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        let audio = renderer.render(frames: rowFrames * 2)

        let endOfFirstRowPeak = audio.dropFirst(rowFrames - tickFrames).prefix(tickFrames).map { abs($0) }.max() ?? 0
        let startOfSecondRowPeak = audio.dropFirst(rowFrames).prefix(tickFrames).map { abs($0) }.max() ?? 0

        XCTAssertLessThan(endOfFirstRowPeak, 0.08)
        XCTAssertGreaterThan(startOfSecondRowPeak, 0.2)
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
            effect: EffectCommand(code: "0", argument: 0x47),
            amigaPeriod: 428
        )

        let sampleRate = 7_093_789.2 / (2.0 * 428.0)
        let rowFrames = OfflineRenderer.rowFrameCount(tempo: 125, speed: 3, sampleRate: sampleRate)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        _ = renderer.render(frames: 1)
        let baseTone = renderer.activeTones.first
        var displayedNotes = Set(baseTone.map { [$0.midiNote] } ?? [])
        for _ in 1..<rowFrames {
            _ = renderer.render(frames: 1)
            if let note = renderer.activeTones.first?.midiNote {
                displayedNotes.insert(note)
            }
        }

        XCTAssertEqual(displayedNotes, Set(baseTone.map { [$0.midiNote, $0.midiNote + 4, $0.midiNote + 7] } ?? []))
    }

    private func zeroCrossings(_ samples: [Float]) -> Int {
        zip(samples, samples.dropFirst()).filter { previous, next in
            (previous < 0 && next >= 0) || (previous >= 0 && next < 0)
        }.count
    }

    private func twoSingleRowPatternSong() -> PaulincheSong {
        let pattern0 = Pattern(id: 0, rowCount: 1)
        let pattern1 = Pattern(id: 1, rowCount: 1)
        return PaulincheSong(
            tempo: 125,
            speed: 1,
            orders: [OrderEntry(patternID: 0), OrderEntry(patternID: 1)],
            patterns: [pattern0, pattern1]
        )
    }

    private func stereoProbeSong() -> PaulincheSong {
        var song = PaulincheSong(channelCount: 4)
        song.instruments.append(.sample(Self.clickSample()))
        return song
    }

    private static func clickSample() -> SampleInstrument {
        SampleInstrument(
            name: "Probe",
            metadata: SampleMetadata(frameCount: 1, sampleRate: 8_000, channelCount: 1),
            frames: [1],
            loop: SampleLoop(startFrame: 0, endFrame: 1)
        )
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

private func estimatedFrequency(in audio: [Float], row: Int, rowFrames: Int, sampleRate: Double) -> Double {
    let start = row * rowFrames
    let end = min(audio.count, start + rowFrames)
    guard start >= 0, start + 1 < end else { return 0 }
    var positiveCrossings = 0
    for index in (start + 1)..<end where audio[index - 1] <= 0 && audio[index] > 0 {
        positiveCrossings += 1
    }
    return Double(positiveCrossings) / (Double(end - start) / sampleRate)
}
