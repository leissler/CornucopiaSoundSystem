import XCTest
@testable import PaulincheCore

final class MIDIRecordingTests: XCTestCase {
    func testParsesNoteOn() {
        let message = MIDIMessageParser.parse(bytes: [0x90, 60, 100])

        XCTAssertEqual(message, .noteOn(channel: 0, note: Note(.c, octave: 4), velocity: 100))
    }

    func testParsesZeroVelocityNoteOnAsNoteOff() {
        let message = MIDIMessageParser.parse(bytes: [0x91, 61, 0])

        XCTAssertEqual(message, .noteOff(channel: 1, note: Note(.cSharp, octave: 4), velocity: 0))
    }

    func testMIDIRecordingBridgeWritesPatternCell() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.selectedInstrument = 2

        MIDIRecordingBridge.handle(.noteOn(channel: 0, note: Note(.e, octave: 4), velocity: 96), state: &state)

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.e, octave: 4))
        XCTAssertEqual(cell.instrument, 2)
        XCTAssertEqual(cell.volume, 48)
    }

    func testPatternRecorderAcceptsAnExplicitPerformancePadInstrument() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.selectedInstrument = 1

        PatternRecorder.recordNoteOn(
            Note(.d, octave: 3),
            velocity: 127,
            instrumentOverride: 7,
            state: &state
        )

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.d, octave: 3))
        XCTAssertEqual(cell.instrument, 7)
    }

    func testStepEditNoteOffKeepsTheAdvancedCursorPosition() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        let note = Note(.e, octave: 4)

        MIDIRecordingBridge.handle(.noteOn(channel: 0, note: note, velocity: 96), state: &state)
        XCTAssertEqual(state.cursor.row, 1)

        MIDIRecordingBridge.handle(.noteOff(channel: 0, note: note, velocity: 0), state: &state)

        XCTAssertEqual(state.cursor.row, 1)
    }

    func testMIDIRecordingBridgeWritesThePatternAtTheCurrentArrangementPosition() {
        var state = PaulincheAppState()
        state.song.patterns.append(Pattern(id: 1))
        state.song.orders.append(OrderEntry(patternID: 1))
        state.cursor.order = 1
        state.playback.isRecording = true
        state.playback.isPlaying = true

        MIDIRecordingBridge.handle(
            .noteOn(channel: 0, note: Note(.a, octave: 4), velocity: 100),
            state: &state
        )

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[0].isEmpty)
        XCTAssertEqual(state.song.patterns[1].rows[0].cells[0].note, Note(.a, octave: 4))
    }

    func testMIDIRecordingBridgeCanRecordNoteCut() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.cursor.row = 4

        MIDIRecordingBridge.handle(
            .noteOff(channel: 0, note: Note(.e, octave: 4), velocity: 0),
            state: &state,
            options: RecordingOptions(noteOffBehavior: .noteCut)
        )

        let cell = state.song.patterns[0].rows[4].cells[0]
        XCTAssertEqual(cell.effect, .noteCut())
        XCTAssertEqual(state.cursor.row, 5)
    }

    func testLegacyNoteCutCommandNormalizesToMODCompatibleEC0() throws {
        let data = Data("""
        {"code":"NC","argument":0}
        """.utf8)

        let effect = try JSONDecoder().decode(EffectCommand.self, from: data)

        XCTAssertEqual(effect.code, "E")
        XCTAssertEqual(effect.argument, 0xC0)
    }
}
