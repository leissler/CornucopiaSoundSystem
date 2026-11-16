import XCTest
@testable import PaulincheCore

final class PatternGhostFlagAnalyzerTests: XCTestCase {
    func testShortOneShotEndsInsidePattern() throws {
        let sample = makeSample(frameCount: 11_025, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        let flag = try XCTUnwrap(flags.first)
        XCTAssertEqual(flags.count, 1)
        XCTAssertEqual(flag.channel, 0)
        XCTAssertEqual(flag.startRow, 0)
        XCTAssertEqual(flag.endRow, 2.083, accuracy: 0.01)
        XCTAssertEqual(flag.endReason, .naturalEnd)
    }

    func testLongOneShotIsCutByLaterNote() throws {
        let sample = makeSample(frameCount: 88_200, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 16)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[3].cells[0] = PatternCell(note: Note(.d, octave: 4))

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        XCTAssertEqual(flags.count, 2)
        XCTAssertEqual(flags[0].startRow, 0)
        XCTAssertEqual(flags[0].endRow, 3, accuracy: 0.001)
        XCTAssertEqual(flags[0].endReason, .cutByNote(row: 3))
    }

    func testNaturalEndBeforeLaterNoteIsNotMarkedAsCut() throws {
        let sample = makeSample(frameCount: 11_025, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 16)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[6].cells[0] = PatternCell(note: Note(.d, octave: 4))

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        XCTAssertEqual(flags.count, 2)
        XCTAssertEqual(flags[0].endRow, 2.083, accuracy: 0.01)
        XCTAssertEqual(flags[0].endReason, .naturalEnd)
    }

    func testLongOneShotContinuesPastPattern() throws {
        let sample = makeSample(frameCount: 88_200, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 4)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        let flag = try XCTUnwrap(flags.first)
        XCTAssertEqual(flag.endRow, 4, accuracy: 0.001)
        XCTAssertEqual(flag.endReason, .continuesPastPattern)
    }

    func testLoopedSampleIsCutByLaterNote() throws {
        let sample = makeSample(
            frameCount: 88_200,
            sampleRate: 44_100,
            loop: SampleLoop(startFrame: 128, endFrame: 256)
        )
        var song = makeSong(instrument: .sample(sample), rowCount: 16)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[5].cells[0] = PatternCell(note: Note(.d, octave: 4))

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        XCTAssertEqual(flags.count, 2)
        XCTAssertEqual(flags[0].endRow, 5, accuracy: 0.001)
        XCTAssertEqual(flags[0].endReason, .cutByNote(row: 5))
    }

    func testLoopedSampleContinuesPastPattern() throws {
        let sample = makeSample(
            frameCount: 88_200,
            sampleRate: 44_100,
            loop: SampleLoop(startFrame: 128, endFrame: 256)
        )
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        let flag = try XCTUnwrap(flags.first)
        XCTAssertEqual(flag.endRow, 8, accuracy: 0.001)
        XCTAssertEqual(flag.endReason, .loopContinuesPastPattern)
    }

    func testHigherPitchProducesShorterFlag() throws {
        let sample = makeSample(frameCount: 44_100, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 16)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[8].cells[1] = PatternCell(note: Note(.c, octave: 5), instrument: 0)

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        let low = try XCTUnwrap(flags.first { $0.channel == 0 })
        let high = try XCTUnwrap(flags.first { $0.channel == 1 })
        XCTAssertGreaterThan(low.endRow - Double(low.startRow), high.endRow - Double(high.startRow))
    }

    func testNoteWithoutInstrumentUsesCurrentChannelInstrument() throws {
        let sample = makeSample(frameCount: 11_025, sampleRate: 44_100)
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(instrument: 0)
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.c, octave: 4))

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        let flag = try XCTUnwrap(flags.first)
        XCTAssertEqual(flag.startRow, 2)
        XCTAssertEqual(flag.instrumentID, sample.id)
    }

    func testZeroSustainWavetableEndsNaturallyOnGrooveTimeline() throws {
        let wavetable = makeWavetable(attack: 0, decay: 0.22, sustain: 0)
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 8)
        song.groove = [6, 7]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)

        let flag = try XCTUnwrap(PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song).first)

        XCTAssertEqual(flag.endRow, 1.714, accuracy: 0.01)
        XCTAssertEqual(flag.endReason, .naturalEnd)
    }

    func testSustainedWavetableIsCutByLaterNote() throws {
        let wavetable = makeWavetable(attack: 0, decay: 0.1, sustain: 0.5)
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[5].cells[0] = PatternCell(note: Note(.d, octave: 3))

        let flags = PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song)

        XCTAssertEqual(flags[0].endRow, 5, accuracy: 0.001)
        XCTAssertEqual(flags[0].endReason, .cutByNote(row: 5))
    }

    func testDisabledWavetableEnvelopeContinuesPastPattern() throws {
        var wavetable = makeWavetable(attack: 0, decay: 0.01, sustain: 0)
        wavetable.synthProgram.amplitudeEnvelope.isEnabled = false
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 4)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let flag = try XCTUnwrap(PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song).first)

        XCTAssertEqual(flag.endRow, 4, accuracy: 0.001)
        XCTAssertEqual(flag.endReason, .loopContinuesPastPattern)
    }

    private func makeSong(instrument: Instrument, rowCount: Int) -> PaulincheSong {
        var pattern = Pattern(id: 0, rowCount: rowCount, channelCount: 4)
        pattern.name = "Test"
        return PaulincheSong(
            title: "Ghost Flags",
            channelCount: 4,
            tempo: 125,
            speed: 6,
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: [instrument]
        )
    }

    private func makeSample(
        frameCount: Int,
        sampleRate: Double,
        rootNote: Note = Note(.c, octave: 4),
        loop: SampleLoop? = nil
    ) -> SampleInstrument {
        SampleInstrument(
            name: "Sample",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: sampleRate, channelCount: 1),
            frames: Array(repeating: 0.25, count: frameCount),
            rootNote: rootNote,
            loop: loop
        )
    }

    private func makeWavetable(attack: Double, decay: Double, sustain: Double) -> WavetableInstrument {
        var wavetable = WavetableEditor.generatedInstrument(
            name: "Flag Synth",
            waveform: .pulse,
            frameSize: 32
        )
        wavetable.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: attack,
            decay: decay,
            sustain: sustain
        )
        return wavetable
    }
}
