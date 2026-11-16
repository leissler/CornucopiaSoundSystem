import XCTest
@testable import PaulincheCore

final class ChordArpeggioTests: XCTestCase {
    func testMajorTriadEncodesAs047() {
        let result = ChordArpeggio.encode([Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4)])
        XCTAssertEqual(result, .arpeggio(.init(rootNote: Note(.c, octave: 4), effectArgument: 0x47)))
    }

    func testMinorTriadEncodesAs037() {
        let result = ChordArpeggio.encode([Note(.a, octave: 3), Note(.c, octave: 4), Note(.e, octave: 4)])
        XCTAssertEqual(result, .arpeggio(.init(rootNote: Note(.a, octave: 3), effectArgument: 0x37)))
    }

    func testTwoNotesEncodeWithEmptyLowNibble() {
        let result = ChordArpeggio.encode([Note(.c, octave: 4), Note(.g, octave: 4)])
        XCTAssertEqual(result, .arpeggio(.init(rootNote: Note(.c, octave: 4), effectArgument: 0x70)))
    }

    func testInversionNormalizesToRootPosition() {
        // First inversion C major (E-G-C) — the lowest pitch becomes the root.
        let result = ChordArpeggio.encode([Note(.e, octave: 4), Note(.g, octave: 4), Note(.c, octave: 5)])
        XCTAssertEqual(result, .arpeggio(.init(rootNote: Note(.e, octave: 4), effectArgument: 0x38)))
    }

    func testDuplicatePitchesCollapse() {
        let result = ChordArpeggio.encode([Note(.c, octave: 4), Note(.c, octave: 4)])
        XCTAssertEqual(result, .single(Note(.c, octave: 4)))
    }

    func testMoreThanThreeNotesUseTheLowestThree() {
        let result = ChordArpeggio.encode([
            Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4), Note(.b, octave: 4),
        ])
        XCTAssertEqual(result, .arpeggio(.init(rootNote: Note(.c, octave: 4), effectArgument: 0x47)))
    }

    func testSpanBeyondFifteenSemitonesIsUnencodable() {
        let result = ChordArpeggio.encode([Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 5)])
        XCTAssertEqual(result, .unencodable)
    }
}

final class ChordRecordingTests: XCTestCase {
    private let chordOptions = RecordingOptions(chordsBecomeArpeggios: true)

    private func makeRecordingState() -> PaulincheAppState {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.selectedInstrument = 1
        return state
    }

    func testChordRetroEditsFirstRowIntoArpeggioWithoutAdvancing() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        let first = PatternRecorder.recordNoteOn(
            Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(first, .note)
        XCTAssertEqual(state.cursor.row, 1)

        let second = PatternRecorder.recordNoteOn(
            Note(.c, octave: 4), velocity: 100, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(second, .arpeggio(root: Note(.c, octave: 4), argument: 0x40))

        let third = PatternRecorder.recordNoteOn(
            Note(.g, octave: 4), velocity: 100, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(third, .arpeggio(root: Note(.c, octave: 4), argument: 0x47))

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.c, octave: 4))
        XCTAssertEqual(cell.instrument, 1)
        XCTAssertEqual(cell.volume, 64, "the first note's velocity keeps the volume column")
        XCTAssertEqual(cell.effect, EffectCommand(code: "0", argument: 0x47))
        XCTAssertEqual(state.cursor.row, 1, "chord tones must not advance the cursor further")
    }

    func testReleasingAllNotesClosesTheChordAndTheNextNoteStartsFresh() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        PatternRecorder.recordNoteOff(Note(.c, octave: 4), state: &state, options: chordOptions, context: &context)
        PatternRecorder.recordNoteOff(Note(.e, octave: 4), state: &state, options: chordOptions, context: &context)

        let next = PatternRecorder.recordNoteOn(
            Note(.d, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(next, .note)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[0].note, Note(.d, octave: 4))
        XCTAssertEqual(state.cursor.row, 2)
    }

    func testTooWideChordKeepsTheSingleNote() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        let outcome = PatternRecorder.recordNoteOn(
            Note(.g, octave: 5), velocity: 127, state: &state, options: chordOptions, context: &context
        )

        XCTAssertEqual(outcome, .arpeggioSpanTooWide)
        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.c, octave: 4))
        XCTAssertNil(cell.effect)
    }

    func testForeignEditInvalidatesTheOpenRow() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.b, octave: 2))

        let outcome = PatternRecorder.recordNoteOn(
            Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(outcome, .none)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.b, octave: 2))
    }

    func testPartialChordReleaseSuppressesNoteCut() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()
        var options = chordOptions
        options.noteOffBehavior = .noteCut

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: options, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: options, context: &context)
        PatternRecorder.recordNoteOff(Note(.e, octave: 4), state: &state, options: options, context: &context)

        XCTAssertNil(state.song.patterns[0].rows[1].cells[0].effect, "a partial release must not write a cut")

        PatternRecorder.recordNoteOff(Note(.c, octave: 4), state: &state, options: options, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[0].effect, .noteCut())
    }

    private func makeLiveRecordingState() -> PaulincheAppState {
        var state = makeRecordingState()
        state.playback.isPlaying = true
        return state
    }

    /// The live path aligns the cursor with the play head before every event,
    /// so the tests place it the same way instead of inheriting the step
    /// advance the previous note left behind.
    private func playHead(_ row: Int, _ state: inout PaulincheAppState) {
        state.cursor.row = row
    }

    func testHeldChordRestatesTheArpeggioOnEveryRowThePlayHeadEnters() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].effect, EffectCommand(code: "0", argument: 0x40))

        // 0xy is scoped to its row, so a chord held across rows has to keep
        // restating it or the arpeggio dies after one row.
        for row in 1...3 {
            state.cursor.row = row
            PatternRecorder.continueChordArpeggio(row: row, state: &state, options: chordOptions, context: &context)
        }

        for row in 1...3 {
            let cell = state.song.patterns[0].rows[row].cells[0]
            XCTAssertEqual(cell.effect, EffectCommand(code: "0", argument: 0x40), "row \(row) must carry the arpeggio")
            XCTAssertNil(cell.note, "the sustained note must not be retriggered")
        }
    }

    func testAThinnedGripKeepsSoundingThroughTheGraceWindowThenStops() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        PatternRecorder.recordNoteOff(Note(.e, octave: 4), state: &state, options: chordOptions, eventTime: 1, context: &context)

        // Lifting a finger to re-grip must not punch a hole in the arpeggio.
        state.cursor.row = 2
        PatternRecorder.continueChordArpeggio(row: 2, state: &state, options: chordOptions, eventTime: 1.02, context: &context)
        XCTAssertEqual(
            state.song.patterns[0].rows[2].cells[0].effect,
            EffectCommand(code: "0", argument: 0x40),
            "the arpeggio holds while the grip is unsettled"
        )

        // Nothing came back, so once the window closes it really stops.
        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 1.5, context: &context)
        XCTAssertNil(state.song.patterns[0].rows[3].cells[0].effect, "one held note is no chord")
    }

    /// The re-grip artefacts: a finger lands before the other lifts, so the
    /// chord momentarily reads as something nobody played. Those states must
    /// never reach the pattern.
    func testTransientStatesOfARegripAreNeverWritten() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.02, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].effect, EffectCommand(code: "0", argument: 0x47))

        // Swap the fifth for a sixth: the fifth lifts, a row passes, the
        // sixth lands. The bare third in between is a state of the hand, not
        // of the music.
        PatternRecorder.recordNoteOff(Note(.g, octave: 4), state: &state, options: chordOptions, eventTime: 5, context: &context)
        state.cursor.row = 4
        PatternRecorder.continueChordArpeggio(row: 4, state: &state, options: chordOptions, eventTime: 5.02, context: &context)
        PatternRecorder.recordNoteOn(Note(.a, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 5.05, context: &context)
        state.cursor.row = 5
        PatternRecorder.continueChordArpeggio(row: 5, state: &state, options: chordOptions, eventTime: 5.2, context: &context)

        XCTAssertEqual(
            state.song.patterns[0].rows[4].cells[0].effect,
            EffectCommand(code: "0", argument: 0x47),
            "the row mid-swap keeps the old grip instead of a transient"
        )
        XCTAssertEqual(
            state.song.patterns[0].rows[5].cells[0].effect,
            EffectCommand(code: "0", argument: 0x49),
            "the settled grip lands once the window closed"
        )
    }

    func testContinuationYieldsToRowsThatAlreadyCarryContent() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()
        let existing = PatternCell(note: Note(.g, octave: 3), instrument: 2)
        state.song.patterns[0].rows[2].cells[0] = existing

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        state.cursor.row = 2
        PatternRecorder.continueChordArpeggio(row: 2, state: &state, options: chordOptions, context: &context)

        XCTAssertEqual(state.song.patterns[0].rows[2].cells[0], existing)
    }

    func testChordChangedMidHoldUpdatesTheCurrentRowsArpeggio() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        state.cursor.row = 2
        PatternRecorder.continueChordArpeggio(row: 2, state: &state, options: chordOptions, eventTime: 0.5, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[0].effect, EffectCommand(code: "0", argument: 0x40))

        // Minor third replaces the major third long after the grip started,
        // while the root stays down.
        PatternRecorder.recordNoteOff(Note(.e, octave: 4), state: &state, options: chordOptions, eventTime: 1, context: &context)
        PatternRecorder.recordNoteOn(Note(.dSharp, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 1.01, context: &context)
        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 1.2, context: &context)

        let reshaped = state.song.patterns[0].rows[3].cells[0]
        XCTAssertEqual(reshaped.effect, EffectCommand(code: "0", argument: 0x30), "the offsets follow the new chord")
        XCTAssertNil(reshaped.note, "reshaping a sounding grip must not restate the root")
    }

    /// The bug the grace window exists for: grabbing three keys is never
    /// simultaneous, and at a fast tempo the play head can cross a row
    /// between them. Without grace the stragglers wrote fresh root notes.
    func testAGripAssembledAcrossARowBoundaryStaysOneEvent() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        // The head has already moved on when the remaining fingers land.
        playHead(1, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.03, context: &context)
        playHead(2, &state)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.06, context: &context)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].effect, EffectCommand(code: "0", argument: 0x47))
        for row in 1...2 {
            let cell = state.song.patterns[0].rows[row].cells[0]
            XCTAssertNil(cell.note, "no straggler may become its own event")
            XCTAssertEqual(cell.effect, EffectCommand(code: "0", argument: 0x47), "assembly rows are backfilled, not skipped")
        }
    }

    func testAMovedRootStartsAFreshEventBecauseArpeggioCannotReachDown() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        let firstRow = state.song.patterns[0].rows[0].cells[0]

        // A note below the root cannot be expressed as an upward offset, so
        // this one legitimately needs its own event.
        playHead(4, &state)
        PatternRecorder.recordNoteOn(Note(.a, octave: 3), velocity: 127, state: &state, options: chordOptions, eventTime: 1, context: &context)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0], firstRow, "row 0 must stay as played")
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[0].note, Note(.a, octave: 3))
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[0].effect, EffectCommand(code: "0", argument: 0x3A))
    }

    func testStepEditStillGrowsTheChordInPlaceWhileStopped() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].effect, EffectCommand(code: "0", argument: 0x40))
        XCTAssertTrue(state.song.patterns[0].rows[1].cells[0].isEmpty, "no play head means no second event")
        XCTAssertEqual(state.cursor.row, 1)
    }

    /// A fast re-grip passes through a single held note; only presses commit,
    /// so the arpeggio must run through without a one-row hole.
    func testAFastRegripThroughASingleNoteLeavesNoGap() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)

        state.cursor.row = 1
        PatternRecorder.continueChordArpeggio(row: 1, state: &state, options: chordOptions, eventTime: 1, context: &context)
        PatternRecorder.recordNoteOff(Note(.e, octave: 4), state: &state, options: chordOptions, eventTime: 5, context: &context)
        state.cursor.row = 2
        PatternRecorder.continueChordArpeggio(row: 2, state: &state, options: chordOptions, eventTime: 5.05, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 5.15, context: &context)
        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 5.2, context: &context)

        for row in 1...3 {
            XCTAssertEqual(
                state.song.patterns[0].rows[row].cells[0].effect,
                EffectCommand(code: "0", argument: 0x40),
                "row \(row) must carry the arpeggio without a hole"
            )
        }
    }

    /// Slow grabs still mean one chord: a second note within the assembly
    /// window lands on the first note's row even when the play head has
    /// crossed rows in between, so the arpeggio starts where the chord does.
    func testASlowlyAssembledGripStartsOnTheOpeningRow() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.d, octave: 6), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        // Two rows pass before the second finger lands.
        playHead(2, &state)
        PatternRecorder.recordNoteOn(Note(.g, octave: 6), velocity: 127, state: &state, options: chordOptions, eventTime: 0.2, context: &context)

        let opening = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(opening.note, Note(.d, octave: 6))
        XCTAssertEqual(opening.effect, EffectCommand(code: "0", argument: 0x50), "the chord starts where its first note was played")
        for row in 1...2 {
            let cell = state.song.patterns[0].rows[row].cells[0]
            XCTAssertNil(cell.note, "the straggler must not become its own event")
            XCTAssertEqual(cell.effect, EffectCommand(code: "0", argument: 0x50), "the rows the head crossed during assembly carry the chord")
        }
    }

    /// The legato re-grip: the new finger lands before the old one lifts, so
    /// the grip momentarily reads as a four-note chord whose lowest three are
    /// something nobody meant. The lift that follows reveals the intended
    /// grip and must converge the gesture's rows onto it retroactively.
    func testAnOverlappedRegripLeavesNoTransientBehind() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        // {C,F,G} = 0x57 assembled normally.
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.f, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.02, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].effect, EffectCommand(code: "0", argument: 0x57))

        state.cursor.row = 1
        PatternRecorder.continueChordArpeggio(row: 1, state: &state, options: chordOptions, eventTime: 1, context: &context)
        state.cursor.row = 2
        PatternRecorder.continueChordArpeggio(row: 2, state: &state, options: chordOptions, eventTime: 2, context: &context)

        // Re-grip to {C,E,G}: E lands first — the moment of {C,E,F,G} reads
        // as 0x45 — then F lifts.
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 5.0, context: &context)
        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 5.05, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[0].effect, EffectCommand(code: "0", argument: 0x45), "mid-gesture the transient is briefly visible")
        PatternRecorder.recordNoteOff(Note(.f, octave: 4), state: &state, options: chordOptions, eventTime: 5.1, context: &context)
        state.cursor.row = 4
        PatternRecorder.continueChordArpeggio(row: 4, state: &state, options: chordOptions, eventTime: 5.2, context: &context)

        XCTAssertEqual(state.song.patterns[0].rows[1].cells[0].effect, EffectCommand(code: "0", argument: 0x57), "settled history stays as heard")
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[0].effect, EffectCommand(code: "0", argument: 0x57))
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[0].effect, EffectCommand(code: "0", argument: 0x47), "the transient converges to the intended grip")
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[0].effect, EffectCommand(code: "0", argument: 0x47))
    }

    /// MIDI events can both land between two UI telemetry polls. The row that
    /// is already sounding remains history, while the next row must receive
    /// the settled grip directly without an intermediate state.
    func testACompleteRegripBetweenTelemetryPollsStartsSettledOnTheNextRow() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        PatternRecorder.recordNoteOn(Note(.f, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.02, context: &context)

        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 4, context: &context)
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[0].effect, EffectCommand(code: "0", argument: 0x57))

        // No continuation call occurs between these two input events.
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 5, context: &context)
        PatternRecorder.recordNoteOff(Note(.f, octave: 4), state: &state, options: chordOptions, eventTime: 5.01, context: &context)

        XCTAssertEqual(
            state.song.patterns[0].rows[3].cells[0].effect,
            EffectCommand(code: "0", argument: 0x57),
            "the already sounding row stays as heard"
        )
        state.cursor.row = 4
        PatternRecorder.continueChordArpeggio(row: 4, state: &state, options: chordOptions, eventTime: 5.1, context: &context)
        XCTAssertEqual(
            state.song.patterns[0].rows[4].cells[0].effect,
            EffectCommand(code: "0", argument: 0x47),
            "the next row must start with the settled grip"
        )
    }

    /// Moving the root upward is revealed by releasing the old root. It still
    /// leaves a held chord and therefore needs a fresh root event rather than
    /// being mistaken for the end of the arpeggio.
    func testAnOverlappedUpwardRootMoveStartsAFreshArpeggioEvent() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.02, context: &context)

        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 4, context: &context)

        // D lands before C lifts: {C,D,E,G} is transient, {D,E,G} is meant.
        PatternRecorder.recordNoteOn(Note(.d, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 5, context: &context)
        PatternRecorder.recordNoteOff(Note(.c, octave: 4), state: &state, options: chordOptions, eventTime: 5.01, context: &context)

        let transition = state.song.patterns[0].rows[3].cells[0]
        XCTAssertEqual(transition.note, Note(.d, octave: 4))
        XCTAssertEqual(transition.effect, EffectCommand(code: "0", argument: 0x25))

        state.cursor.row = 4
        PatternRecorder.continueChordArpeggio(row: 4, state: &state, options: chordOptions, eventTime: 5.2, context: &context)
        XCTAssertNil(state.song.patterns[0].rows[4].cells[0].note)
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[0].effect, EffectCommand(code: "0", argument: 0x25))
    }

    func testASettledUpwardRootMoveHoldsTheOldGripUntilTheNewEvent() {
        var state = makeLiveRecordingState()
        var context = ChordRecordingContext()

        playHead(0, &state)
        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0, context: &context)
        PatternRecorder.recordNoteOn(Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.01, context: &context)
        PatternRecorder.recordNoteOn(Note(.g, octave: 4), velocity: 127, state: &state, options: chordOptions, eventTime: 0.02, context: &context)

        state.cursor.row = 3
        PatternRecorder.continueChordArpeggio(row: 3, state: &state, options: chordOptions, eventTime: 4, context: &context)
        PatternRecorder.recordNoteOff(Note(.c, octave: 4), state: &state, options: chordOptions, eventTime: 5, context: &context)

        state.cursor.row = 4
        PatternRecorder.continueChordArpeggio(row: 4, state: &state, options: chordOptions, eventTime: 5.1, context: &context)
        XCTAssertEqual(
            state.song.patterns[0].rows[4].cells[0].effect,
            EffectCommand(code: "0", argument: 0x47),
            "the grace window must carry the old chord instead of opening a gap"
        )

        state.cursor.row = 5
        let outcome = PatternRecorder.continueChordArpeggio(row: 5, state: &state, options: chordOptions, eventTime: 5.3, context: &context)
        XCTAssertEqual(outcome, .arpeggio(root: Note(.e, octave: 4), argument: 0x30))
        XCTAssertEqual(state.song.patterns[0].rows[5].cells[0].note, Note(.e, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[5].cells[0].effect, EffectCommand(code: "0", argument: 0x30))
    }

    func testStoppingRecordingResetsTheContext() {
        var state = makeRecordingState()
        var context = ChordRecordingContext()

        PatternRecorder.recordNoteOn(Note(.c, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context)
        state.playback.isRecording = false

        let outcome = PatternRecorder.recordNoteOn(
            Note(.e, octave: 4), velocity: 127, state: &state, options: chordOptions, context: &context
        )
        XCTAssertEqual(outcome, .none)
        XCTAssertEqual(context, ChordRecordingContext())
    }
}
