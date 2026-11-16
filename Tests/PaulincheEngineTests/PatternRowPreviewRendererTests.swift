import XCTest
@testable import PaulincheCore
@testable import PaulincheEngine

final class PatternRowPreviewRendererTests: XCTestCase {
    private static let sampleRate = 44_100.0

    /// One square period at the engine rate: at its root the voice alternates
    /// sign every frame, +12 semitones doubles the increment and the two-frame
    /// loop degenerates to a constant — so pitch steps show up as a change in
    /// the sign-flip rate.
    private func makeSquareSong() -> PaulincheSong {
        var song = PaulincheSong()
        song.instruments = [
            .sample(SampleInstrument(
                name: "Square",
                metadata: SampleMetadata(frameCount: 2, sampleRate: Self.sampleRate, channelCount: 1),
                frames: [1, -1],
                rootNote: Note(.c, octave: 4),
                loop: SampleLoop(startFrame: 0, endFrame: 2)
            )),
        ]
        return song
    }

    private func signFlips<S: Sequence>(_ samples: S) -> Int where S.Element == Float {
        var flips = 0
        var previous: Float?
        for sample in samples {
            if let previous, previous * sample < 0 {
                flips += 1
            }
            previous = sample
        }
        return flips
    }

    private var tickFrames: Int {
        Int(Self.sampleRate * PlaybackTiming.hostTickSeconds(tempo: 125))
    }

    func testRowPreviewPlaysTheArpeggioEffect() {
        var song = makeSquareSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            effect: EffectCommand(code: "0", argument: 0xC0)
        )

        let buffer = PatternRowPreviewRenderer.render(song: song, order: 0, row: 0)
        XCTAssertFalse(buffer.isEmpty)

        let tick = tickFrames
        let margin = 32
        let rootWindow = buffer[margin..<(tick - margin)]
        let stepXWindow = buffer[(tick + margin)..<(tick * 2 - margin)]
        let stepYWindow = buffer[(tick * 2 + margin)..<(tick * 3 - margin)]
        XCTAssertGreaterThan(signFlips(rootWindow), 500, "tick 0 plays the root note")
        XCTAssertEqual(signFlips(stepXWindow), 0, "tick 1 plays +12 semitones (doubled increment)")
        XCTAssertGreaterThan(signFlips(stepYWindow), 500, "y = 0 returns to the root on tick 2")
    }

    func testRowScopedEffectsEndAfterTheRowWhileTheVoiceRingsOn() {
        var song = makeSquareSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            effect: EffectCommand(code: "0", argument: 0xC0)
        )

        let buffer = PatternRowPreviewRenderer.render(song: song, order: 0, row: 0)
        let rowFrames = tickFrames * 6
        let tailWindow = buffer[(rowFrames + tickFrames)..<min(buffer.count, rowFrames + tickFrames * 3)]
        XCTAssertGreaterThan(tailWindow.count, 1_000, "the looping voice rings into the tail")
        XCTAssertGreaterThan(
            signFlips(tailWindow),
            tailWindow.count - 64,
            "the tail holds the plain root — the arpeggio ended with its row"
        )
    }

    func testNextRowNeverTriggersInThePreview() {
        var song = makeSquareSong()
        // A short one-shot on the audited row, a fresh loud note on the next:
        // the preview must fall silent once the one-shot ends.
        song.instruments.append(.sample(SampleInstrument(
            name: "Blip",
            metadata: SampleMetadata(frameCount: 64, sampleRate: Self.sampleRate, channelCount: 1),
            frames: (0..<64).map { $0 % 2 == 0 ? 0.8 : -0.8 },
            rootNote: Note(.c, octave: 4)
        )))
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 1)
        song.patterns[0].rows[1].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let buffer = PatternRowPreviewRenderer.render(song: song, order: 0, row: 0)
        XCTAssertFalse(buffer.isEmpty)
        XCTAssertLessThan(
            buffer.count,
            tickFrames * 2,
            "after the one-shot dies nothing else may sound — row 1 stays silent"
        )
    }

    func testSoloChannelRestrictsThePreviewToThatChannel() {
        var song = makeSquareSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let solo = PatternRowPreviewRenderer.render(song: song, order: 0, row: 0, soloChannel: 0)
        XCTAssertFalse(solo.isEmpty)

        let emptyChannel = PatternRowPreviewRenderer.render(song: song, order: 0, row: 0, soloChannel: 3)
        XCTAssertTrue(emptyChannel.isEmpty, "an empty channel previews as silence")
    }

    func testInstrumentMemoryFromEarlierRowsResolvesBareNotes() {
        var song = makeSquareSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        // Row 4 carries only a note — the instrument comes from row 0.
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.c, octave: 4))

        let buffer = PatternRowPreviewRenderer.render(song: song, order: 0, row: 4)
        XCTAssertFalse(buffer.isEmpty, "the bare note resolves its instrument from the rows before it")
        XCTAssertGreaterThan(signFlips(buffer.prefix(tickFrames)), 500)
    }

    func testLastRowOfTheSongStillRingsOut() {
        var song = makeSquareSong()
        let lastRow = song.patterns[0].rows.count - 1
        song.patterns[0].rows[lastRow].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let buffer = PatternRowPreviewRenderer.render(song: song, order: 0, row: lastRow)
        let rowFrames = tickFrames * 6
        XCTAssertGreaterThan(buffer.count, rowFrames + tickFrames, "the tail survives the song end")
    }
}
