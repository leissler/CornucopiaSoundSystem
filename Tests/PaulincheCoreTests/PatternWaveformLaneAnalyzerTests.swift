import XCTest
@testable import PaulincheCore

final class PatternWaveformLaneAnalyzerTests: XCTestCase {
    func testOneShotProducesChannelAndMixBuckets() throws {
        let sample = makeSample(frameCount: 11_025, sampleRate: 44_100, amplitude: 0.5)
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 32)

        let snapshot = PatternWaveformLaneAnalyzer.analyze(pattern: song.patterns[0], song: song, bucketsPerRow: 4)

        XCTAssertEqual(snapshot.rowCount, 8)
        XCTAssertEqual(snapshot.channelCount, 4)
        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 0, bucket: 0), 0)
        XCTAssertGreaterThan(snapshot.mixBucket(row: 0, bucket: 0), 0)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 4, bucket: 0), 0, accuracy: 0.001)
    }

    func testWaveformBucketsPreserveSignedExtrema() throws {
        let sample = makeSample(frames: [-0.8, -0.2, 0.4, 0.7], sampleRate: 32)
        var song = makeSong(instrument: .sample(sample), rowCount: 2)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 64)

        let snapshot = PatternWaveformLaneAnalyzer.analyze(pattern: song.patterns[0], song: song, bucketsPerRow: 1)
        let bucket = snapshot.laneBucket(channel: 0, row: 0, bucket: 0)

        XCTAssertLessThan(bucket.minLevel, 0)
        XCTAssertGreaterThan(bucket.maxLevel, 0)
        XCTAssertNotEqual(bucket.sampleLevel, 0, accuracy: 0.001)
        XCTAssertEqual(bucket.peak, 0.8, accuracy: 0.001)
    }

    func testLoopedSampleContinuesUntilNextNote() throws {
        let sample = makeSample(
            frameCount: 1_000,
            sampleRate: 1_000,
            amplitude: 0.75,
            loop: SampleLoop(startFrame: 100, endFrame: 300)
        )
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[5].cells[0] = PatternCell(note: Note(.d, octave: 4))

        let snapshot = PatternWaveformLaneAnalyzer.analyze(pattern: song.patterns[0], song: song, bucketsPerRow: 2)

        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 4, bucket: 1), 0)
        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 5, bucket: 0), 0)
    }

    func testInstrumentlessNoteUsesCurrentChannelInstrument() throws {
        let sample = makeSample(frameCount: 11_025, sampleRate: 44_100, amplitude: 0.4)
        var song = makeSong(instrument: .sample(sample), rowCount: 8)
        song.patterns[0].rows[0].cells[1] = PatternCell(instrument: 0)
        song.patterns[0].rows[2].cells[1] = PatternCell(note: Note(.c, octave: 4))

        let snapshot = PatternWaveformLaneAnalyzer.analyze(pattern: song.patterns[0], song: song, bucketsPerRow: 4)

        XCTAssertGreaterThan(snapshot.bucket(channel: 1, row: 2, bucket: 0), 0)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 2, bucket: 0), 0, accuracy: 0.001)
    }

    func testWavetableKickEnvelopeEndsOnGrooveAwareBucket() throws {
        let wavetable = makeWavetable(attack: 0, decay: 0.22, sustain: 0)
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 8)
        song.groove = [6, 7]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)

        let bucketsPerRow = 10
        let snapshot = PatternWaveformLaneAnalyzer.analyze(
            pattern: song.patterns[0],
            song: song,
            bucketsPerRow: bucketsPerRow
        )

        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 0, bucket: 0), 0)
        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 1, bucket: 7), 0)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 1, bucket: 8), 0, accuracy: 0.001)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 2, bucket: 0), 0, accuracy: 0.001)

        let activeBuckets = snapshot.channelBuckets[0].enumerated().compactMap { index, bucket in
            bucket.peak > 0 ? index : nil
        }
        let lastActivePosition = Double(try XCTUnwrap(activeBuckets.last) + 1) / Double(bucketsPerRow)
        let flag = try XCTUnwrap(PatternGhostFlagAnalyzer.analyze(pattern: song.patterns[0], song: song).first)
        XCTAssertEqual(lastActivePosition, flag.endRow, accuracy: 1.0 / Double(bucketsPerRow))
    }

    func testShortWavetableHatEndsInsideFirstRow() throws {
        let wavetable = makeWavetable(attack: 0, decay: 0.06, sustain: 0)
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 4)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 5), instrument: 0)

        let snapshot = PatternWaveformLaneAnalyzer.analyze(
            pattern: song.patterns[0],
            song: song,
            bucketsPerRow: 8
        )

        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 0, bucket: 0), 0)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 0, bucket: 4), 0, accuracy: 0.001)
        XCTAssertEqual(snapshot.bucket(channel: 0, row: 1, bucket: 0), 0, accuracy: 0.001)
    }

    func testSustainedWavetableUsesOutputLevelAndHeadroomUntilRetrigger() throws {
        var wavetable = makeWavetable(attack: 0, decay: 0.2, sustain: 0.5)
        wavetable.outputLevel = 0.4
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 32)
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.d, octave: 3))

        let snapshot = PatternWaveformLaneAnalyzer.analyze(
            pattern: song.patterns[0],
            song: song,
            bucketsPerRow: 4,
            wavetableHeadroom: 0.5
        )

        XCTAssertEqual(snapshot.bucket(channel: 0, row: 0, bucket: 0), 0.1, accuracy: 0.001)
        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 3, bucket: 3), 0)
        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 4, bucket: 0), 0)
    }

    func testDisabledWavetableEnvelopeContinuesThroughPattern() throws {
        var wavetable = makeWavetable(attack: 0, decay: 0.01, sustain: 0)
        wavetable.synthProgram.amplitudeEnvelope.isEnabled = false
        var song = makeSong(instrument: .wavetable(wavetable), rowCount: 4)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let snapshot = PatternWaveformLaneAnalyzer.analyze(
            pattern: song.patterns[0],
            song: song,
            bucketsPerRow: 2
        )

        XCTAssertGreaterThan(snapshot.bucket(channel: 0, row: 3, bucket: 1), 0)
    }

    private func makeSong(instrument: Instrument, rowCount: Int) -> PaulincheSong {
        let pattern = Pattern(id: 0, rowCount: rowCount, channelCount: 4)
        return PaulincheSong(
            title: "Waveform Lanes",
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
        amplitude: Float,
        loop: SampleLoop? = nil
    ) -> SampleInstrument {
        makeSample(
            frames: Array(repeating: amplitude, count: frameCount),
            sampleRate: sampleRate,
            loop: loop
        )
    }

    private func makeSample(
        frames: [Float],
        sampleRate: Double,
        loop: SampleLoop? = nil
    ) -> SampleInstrument {
        SampleInstrument(
            name: "Sample",
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: sampleRate, channelCount: 1),
            frames: frames,
            rootNote: Note(.c, octave: 4),
            loop: loop
        )
    }

    private func makeWavetable(
        attack: Double,
        decay: Double,
        sustain: Double
    ) -> WavetableInstrument {
        var wavetable = WavetableEditor.generatedInstrument(
            name: "Lane Synth",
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
