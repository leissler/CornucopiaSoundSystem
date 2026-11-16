import XCTest
@testable import PaulincheCore

final class RecordingTests: XCTestCase {
    func testRecordNoteOnRequiresRecordMode() {
        var state = PaulincheAppState()

        PatternRecorder.recordNoteOn(Note(.d, octave: 4), velocity: 100, state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[0].isEmpty)
    }

    func testRecordNoteOnWritesVelocityVolumeAndAdvances() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.selectedInstrument = 1

        PatternRecorder.recordNoteOn(Note(.d, octave: 4), velocity: 127, state: &state)

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.d, octave: 4))
        XCTAssertEqual(cell.instrument, 1)
        XCTAssertEqual(cell.volume, 64)
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testRecordNoteOnOverwritesExistingCellByDefault() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.selectedInstrument = 3
        state.song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 1,
            volume: 12,
            effect: EffectCommand(code: "F", argument: 0x02)
        )

        PatternRecorder.recordNoteOn(Note(.d, octave: 4), velocity: 127, state: &state)

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.d, octave: 4))
        XCTAssertEqual(cell.instrument, 3)
        XCTAssertEqual(cell.volume, 64)
        XCTAssertEqual(cell.effect, EffectCommand(code: "F", argument: 0x02))
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testRecordNoteOnUsesCursorChannelAndPreservesEffectContext() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.cursor.channel = 2
        state.selectedInstrument = nil
        state.song.patterns[0].rows[0].cells[2] = PatternCell(
            instrument: 4,
            volume: 12,
            effect: EffectCommand(code: "A", argument: 0x03),
            amigaPeriod: 214
        )

        PatternRecorder.recordNoteOn(Note(.f, octave: 4), velocity: 100, state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[0].isEmpty)
        XCTAssertTrue(state.song.patterns[0].rows[0].cells[1].isEmpty)
        let cell = state.song.patterns[0].rows[0].cells[2]
        XCTAssertEqual(cell.note, Note(.f, octave: 4))
        XCTAssertEqual(cell.instrument, 4)
        XCTAssertEqual(cell.volume, 50)
        XCTAssertEqual(cell.effect, EffectCommand(code: "A", argument: 0x03))
        XCTAssertNil(cell.amigaPeriod)
        XCTAssertEqual(state.cursor.channel, 2)
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testRecordNoteOnCanPreserveExistingCell() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        let existing = PatternCell(note: Note(.c, octave: 4), instrument: 1, volume: 12)
        state.song.patterns[0].rows[0].cells[0] = existing

        PatternRecorder.recordNoteOn(
            Note(.d, octave: 4),
            velocity: 127,
            state: &state,
            options: RecordingOptions(replaceExistingCells: false)
        )

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0], existing)
        XCTAssertEqual(state.cursor.row, 0)
    }
}
