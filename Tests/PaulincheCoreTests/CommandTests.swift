import XCTest
@testable import PaulincheCore

final class CommandTests: XCTestCase {
    func testTimbreClockCommandChangesOnlyTheAddressedSynth() {
        var state = PaulincheAppState()
        state.song.instruments = [.wavetable(WavetableInstrument(name: "Arp"))]
        let assignment = WavetableTimbreClockAssignment(instrumentIndex: 0, clock: .pattern)
        PaulincheCommandExecutor.execute(.setWavetableTimbreClock, payload: .wavetableTimbreClock(assignment), state: &state)
        guard case let .wavetable(wave) = state.song.instruments[0] else { return XCTFail("Missing synth") }
        XCTAssertEqual(wave.synthProgram.timbreClock, .pattern)
        XCTAssertEqual(state.cursor, TrackerCursor())
        let before = state
        PaulincheCommandExecutor.execute(.setWavetableTimbreClock,
            payload: .wavetableTimbreClock(WavetableTimbreClockAssignment(instrumentIndex: 9, clock: .note)), state: &state)
        XCTAssertEqual(state, before)
    }
    func testRegistryCoversEveryCommandID() {
        let registry = PaulincheCommandRegistry()

        XCTAssertEqual(registry.missingDescriptors(), [])
    }

    func testGenerateSynthDemoSongCommandReplacesStateWithShowcase() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.generateSynthDemoSong, state: &state)

        XCTAssertEqual(state.song.title, "Synth Engine Showcase")
        XCTAssertEqual(state.song.channelCount, 4)
        XCTAssertEqual(state.song.orders.count, 4)
        XCTAssertEqual(state.selectedInstrument, 0)
    }

    func testOpenDemoProjectWithoutSongLeavesTheCurrentProjectIntact() {
        var state = PaulincheAppState()
        state.song.title = "Unsaved work"
        let before = state

        PaulincheCommandExecutor.execute(.openDemoProject, state: &state)

        XCTAssertEqual(state, before)
    }

    func testGeneratePercussiveChipDemoSongCommandReplacesStateWithShowcase() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.generatePercussiveChipDemoSong, state: &state)

        XCTAssertEqual(state.song.title, "Percussive Chip Showcase")
        XCTAssertEqual(state.song.channelCount, 4)
        XCTAssertEqual(state.song.orders.count, 4)
        XCTAssertEqual(state.selectedInstrument, 0)
    }

    func testGenerateHybridWavetableDemoSongCommandUsesProvidedAttackBank() throws {
        var state = PaulincheAppState()
        let attack = WavetableAttack(
            name: "Transient",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 8_000, channelCount: 1),
            frames: Array(repeating: 0.5, count: 64)
        )
        let bank = try XCTUnwrap(HybridDemoAttackBank(attacks: Dictionary(
            uniqueKeysWithValues: HybridDemoAttackRole.allCases.map { ($0, attack) }
        )))

        PaulincheCommandExecutor.execute(
            .generateHybridWavetableDemoSong,
            payload: .hybridDemoAttackBank(bank),
            state: &state
        )

        XCTAssertEqual(state.song.title, "Hybrid Transient Showcase")
        XCTAssertEqual(state.song.channelCount, 4)
        XCTAssertEqual(state.song.orders.count, 4)
        XCTAssertEqual(state.selectedInstrument, 0)
    }

    func testInsertNoteWritesCellAndAdvancesCursor() {
        var state = PaulincheAppState()
        state.selectedInstrument = 3

        PaulincheCommandExecutor.execute(.insertNote, payload: .note(Note(.c, octave: 4)), state: &state)

        let written = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(written.note, Note(.c, octave: 4))
        XCTAssertEqual(written.instrument, 3)
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testAbsoluteInstrumentEntryUsesVisibleOneBasedNumber() {
        var state = PaulincheAppState()
        state.cursor.field = .instrument
        state.song.instruments = (0..<8).map { index in
            .wavetable(WavetableEditor.generatedInstrument(name: "Instrument \(index + 1)", waveform: .pulse))
        }

        PaulincheCommandExecutor.execute(
            .setFocusedFieldValue,
            payload: .integer(7),
            state: &state
        )

        XCTAssertEqual(state.cell()?.instrument, 6)
        XCTAssertEqual(state.selectedInstrument, 6)

        PaulincheCommandExecutor.execute(
            .setFocusedFieldValue,
            payload: .integer(0),
            state: &state
        )
        XCTAssertNil(state.cell()?.instrument)
    }

    func testAbsoluteEffectCommandEntryAcceptsNativeMnemonicCodes() throws {
        var state = PaulincheAppState()
        state.cursor.field = .effectCommand

        for code in [
            EffectCommand.preciseTonePortamentoCode,
            EffectCommand.rhythmicGateCode,
            EffectCommand.nativeNoteOffCode,
        ] {
            let index = try XCTUnwrap(EffectCommand.editableCodes.firstIndex(of: code))
            PaulincheCommandExecutor.execute(
                .setFocusedFieldValue,
                payload: .integer(index),
                state: &state
            )
            XCTAssertEqual(state.cell()?.effect?.code, code)
        }
    }

    func testClearCellAndMoveUpClearsCellAndMovesByStepSize() {
        var state = PaulincheAppState()
        state.stepSize = 4
        state.cursor.row = 8
        state.setCell(PatternCell(note: Note(.c, octave: 4), instrument: 1))

        PaulincheCommandExecutor.execute(.clearCellAndMoveUp, state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[8].cells[0].isEmpty)
        XCTAssertEqual(state.cursor.row, 4)
    }

    func testTransportCommandsUpdatePlaybackState() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.cursor.order = 1
        state.cursor.row = 12

        PaulincheCommandExecutor.execute(.transportPlay, state: &state)
        XCTAssertEqual(state.cursor.order, 1)
        XCTAssertEqual(state.cursor.row, 0)
        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)

        PaulincheCommandExecutor.execute(.transportPlay, state: &state)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isPaused)

        state.cursor.row = 12
        PaulincheCommandExecutor.execute(.transportPlay, state: &state)
        XCTAssertEqual(state.cursor.row, 0)
        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)

        PaulincheCommandExecutor.execute(.transportPlay, state: &state)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isPaused)

        state.cursor.row = 12
        PaulincheCommandExecutor.execute(.transportRestartPosition, state: &state)
        XCTAssertEqual(state.cursor.order, 1)
        XCTAssertEqual(state.cursor.row, 12)
        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)

        PaulincheCommandExecutor.execute(.transportRestartPosition, state: &state)
        XCTAssertEqual(state.cursor.row, 12)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isPaused)

        PaulincheCommandExecutor.execute(.transportRestartPosition, state: &state)
        XCTAssertEqual(state.cursor.row, 12)
        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)

        PaulincheCommandExecutor.execute(.transportToggleRecord, state: &state)
        PaulincheCommandExecutor.execute(.transportToggleLoop, state: &state)
        PaulincheCommandExecutor.execute(.transportToggleMetronome, state: &state)
        PaulincheCommandExecutor.execute(.transportRunFromStart, state: &state)

        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
        XCTAssertTrue(state.playback.isRecording)
        XCTAssertEqual(state.playback.loopMode, .pattern)
        XCTAssertTrue(state.playback.isMetronomeEnabled)
        XCTAssertEqual(state.cursor.order, 0)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testChangingSpeedUpdatesTempoButChangingTempoLeavesSpeedAlone() {
        var state = PaulincheAppState()
        state.song.tempo = 138
        state.song.speed = 6

        PaulincheCommandExecutor.execute(.changeSpeed, payload: .integer(1), state: &state)

        XCTAssertEqual(state.song.speed, 7)
        XCTAssertEqual(state.song.tempo, 107)

        PaulincheCommandExecutor.execute(.changeTempo, payload: .integer(31), state: &state)

        XCTAssertEqual(state.song.tempo, 138)
        XCTAssertEqual(state.song.speed, 7)
    }

    func testRecordToggleArmsInputWithoutStartingPlayback() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.transportToggleRecord, state: &state)

        XCTAssertTrue(state.playback.isRecording)
        XCTAssertFalse(state.playback.isPlaying)
    }

    func testRecordArmingNeverChangesTheSelectedLoopMode() {
        var state = PaulincheAppState()
        state.playback.loopMode = .arrangement

        PaulincheCommandExecutor.execute(.transportToggleRecord, state: &state)
        XCTAssertTrue(state.playback.isRecording)
        XCTAssertEqual(state.playback.loopMode, .arrangement)

        PaulincheCommandExecutor.execute(.transportToggleRecord, state: &state)
        XCTAssertFalse(state.playback.isRecording)
        XCTAssertEqual(state.playback.loopMode, .arrangement)
    }

    func testRecordCountInArmsInputWithoutClaimingPlaybackHasStarted() {
        var state = PaulincheAppState()
        state.cursor.row = 12
        state.playback.isPaused = true

        PaulincheCommandExecutor.execute(.transportRecordCountIn, state: &state)

        XCTAssertEqual(state.cursor.row, 0)
        XCTAssertTrue(state.playback.isRecording)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
    }

    func testStopKeepsRecordModeArmed() {
        var state = PaulincheAppState()
        state.playback.isPlaying = true
        state.playback.isRecording = true

        PaulincheCommandExecutor.execute(.transportStop, state: &state)

        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isRecording)
    }

    func testSecondStopReturnsToSongStart() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.cursor.order = 1
        state.cursor.row = 12
        state.playback.isPlaying = true

        PaulincheCommandExecutor.execute(.transportStop, state: &state)

        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertEqual(state.cursor.order, 1)
        XCTAssertEqual(state.cursor.row, 12)

        PaulincheCommandExecutor.execute(.transportStop, state: &state)

        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertEqual(state.cursor.order, 0)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testTransportRewindAndFastForwardSelectOrders() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        state.cursor.order = 1
        state.cursor.row = 12

        PaulincheCommandExecutor.execute(.transportFastForward, state: &state)
        XCTAssertEqual(state.cursor.order, 2)
        XCTAssertEqual(state.cursor.row, 0)

        PaulincheCommandExecutor.execute(.transportRewind, state: &state)
        XCTAssertEqual(state.cursor.order, 1)
    }

    func testChannelMuteAndSoloCommandsTogglePlaybackMix() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.toggleChannelMute, payload: .integer(1), state: &state)
        PaulincheCommandExecutor.execute(.toggleChannelSolo, payload: .integer(2), state: &state)
        PaulincheCommandExecutor.execute(.toggleChannelMute, payload: .integer(12), state: &state)

        XCTAssertEqual(state.playback.mutedChannels, [1])
        XCTAssertEqual(state.playback.soloedChannels, [2])

        PaulincheCommandExecutor.execute(.toggleChannelMute, payload: .integer(1), state: &state)
        PaulincheCommandExecutor.execute(.toggleChannelSolo, payload: .integer(2), state: &state)

        XCTAssertEqual(state.playback.mutedChannels, [])
        XCTAssertEqual(state.playback.soloedChannels, [])
    }

    func testPatternSelectionAndLiveCellEditsAreCommands() {
        var state = PaulincheAppState()
        state.selectedInstrument = 2

        PaulincheCommandExecutor.execute(.moveCursorRows, payload: .integer(8), state: &state)
        PaulincheCommandExecutor.execute(.selectChannel, payload: .integer(2), state: &state)
        PaulincheCommandExecutor.execute(.transposeCellSemitones, payload: .integer(4), state: &state)
        PaulincheCommandExecutor.execute(.changeCellVolume, payload: .integer(-9), state: &state)

        XCTAssertEqual(state.cursor.row, 8)
        XCTAssertEqual(state.cursor.channel, 2)
        let cell = state.song.patterns[0].rows[8].cells[2]
        XCTAssertEqual(cell.note, Note(.e, octave: 4))
        XCTAssertEqual(cell.instrument, 2)
        XCTAssertEqual(cell.volume, 55)
    }

    func testTransposeFocusedNotesEditsCursorNoteWithoutCreatingEmptyCell() {
        var state = PaulincheAppState()
        state.cursor.row = 3
        state.cursor.channel = 1

        PaulincheCommandExecutor.execute(.transposeFocusedNotes, payload: .integer(1), state: &state)
        XCTAssertTrue(state.song.patterns[0].rows[3].cells[1].isEmpty)

        state.song.patterns[0].rows[3].cells[1] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 2,
            volume: 40,
            amigaPeriod: 428
        )

        PaulincheCommandExecutor.execute(.transposeFocusedNotes, payload: .integer(-1), state: &state)

        let cell = state.song.patterns[0].rows[3].cells[1]
        XCTAssertEqual(cell.note, Note(.b, octave: 3))
        XCTAssertEqual(cell.instrument, 2)
        XCTAssertEqual(cell.volume, 40)
        XCTAssertNil(cell.amigaPeriod)
    }

    func testTransposeFocusedNotesEditsSelectedPatternEvents() {
        var state = PaulincheAppState()
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 0, headRow: 3, channelScope: .channel(1))
        state.cursor.row = 3
        state.cursor.channel = 2
        state.song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0, amigaPeriod: 428)
        state.song.patterns[0].rows[1].cells[1] = PatternCell(effect: EffectCommand(code: "F", argument: 6))
        state.song.patterns[0].rows[2].cells[1] = PatternCell(note: Note(.d, octave: 4), instrument: 1)
        state.song.patterns[0].rows[0].cells[2] = PatternCell(note: Note(.g, octave: 4), instrument: 2)
        state.song.patterns[0].rows[3].cells[2] = PatternCell(note: Note(.a, octave: 3), instrument: 3)

        PaulincheCommandExecutor.execute(.transposeFocusedNotes, payload: .integer(2), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].note, Note(.d, octave: 4))
        XCTAssertNil(state.song.patterns[0].rows[0].cells[1].amigaPeriod)
        XCTAssertNil(state.song.patterns[0].rows[1].cells[1].note)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].effect, EffectCommand(code: "F", argument: 6))
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].note, Note(.e, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[2].note, Note(.g, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[2].note, Note(.a, octave: 3))
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(anchorRow: 0, headRow: 3, channelScope: .channel(1)))
    }

    func testTransposeFocusedNotesSupportsOneOctaveDelta() {
        var state = PaulincheAppState()
        state.cursor.row = 3
        state.cursor.channel = 1
        state.song.patterns[0].rows[3].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 2)

        PaulincheCommandExecutor.execute(.transposeFocusedNotes, payload: .integer(12), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1].note, Note(.c, octave: 5))
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1].instrument, 2)
    }

    func testPasteCellWritesWholeSelectedPatternCellAndAdvancesCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.cursor.channel = 2
        let copied = PatternCell(
            note: Note(.a, octave: 3),
            instrument: 5,
            volume: 47,
            effect: EffectCommand(code: "F", argument: 0x02),
            amigaPeriod: 214
        )

        PaulincheCommandExecutor.execute(.pasteCell, payload: .patternCell(copied), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[4].cells[2], copied)
        XCTAssertEqual(state.cursor.row, 5)
    }

    func testDeleteSelectedInstrumentRemovesInstrumentAndRewritesReferences() {
        var state = PaulincheAppState()
        PaulincheCommandExecutor.execute(.createSynthInstrument, state: &state)
        PaulincheCommandExecutor.execute(.createSynthInstrument, state: &state)
        PaulincheCommandExecutor.execute(.createSynthInstrument, state: &state)
        state.selectedInstrument = 1
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        state.song.patterns[0].rows[1].cells[0] = PatternCell(note: Note(.d, octave: 4), instrument: 1)
        state.song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.e, octave: 4), instrument: 2)

        PaulincheCommandExecutor.execute(.deleteSelectedInstrument, state: &state)

        XCTAssertEqual(state.song.instruments.count, 2)
        XCTAssertEqual(state.selectedInstrument, 1)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertNil(state.song.patterns[0].rows[1].cells[0].instrument)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[0].instrument, 1)
    }

    func testSetInstrumentColorUsesCommandPayloadAndRejectsInvalidIndex() {
        var state = PaulincheAppState()
        PaulincheCommandExecutor.execute(.createSynthInstrument, state: &state)

        PaulincheCommandExecutor.execute(
            .setInstrumentColor,
            payload: .instrumentColor(InstrumentColorAssignment(
                instrumentIndex: 0,
                color: .mint
            )),
            state: &state
        )
        XCTAssertEqual(state.song.instruments[0].color, .mint)

        PaulincheCommandExecutor.execute(
            .setInstrumentColor,
            payload: .instrumentColor(InstrumentColorAssignment(
                instrumentIndex: 99,
                color: .red
            )),
            state: &state
        )
        XCTAssertEqual(state.song.instruments[0].color, .mint)

        PaulincheCommandExecutor.execute(
            .setInstrumentColor,
            payload: .instrumentColor(InstrumentColorAssignment(
                instrumentIndex: 0,
                color: nil
            )),
            state: &state
        )
        XCTAssertNil(state.song.instruments[0].color)
    }

    func testClearCellErasesCellAndAdvancesCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.cursor.channel = 2
        state.stepSize = 1
        state.song.patterns[0].rows[4].cells[2] = PatternCell(note: Note(.a, octave: 3), instrument: 5)

        PaulincheCommandExecutor.execute(.clearCell, state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[4].cells[2].isEmpty)
        XCTAssertEqual(state.cursor.row, 5)
    }

    func testClearFocusedVolumePreservesOtherCellFieldsAndAdvancesCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.cursor.channel = 2
        state.cursor.field = .volume
        state.stepSize = 2
        state.song.patterns[0].rows[4].cells[2] = PatternCell(
            note: Note(.a, octave: 3),
            instrument: 5,
            volume: 0,
            effect: EffectCommand(code: "F", argument: 0x02),
            amigaPeriod: 214
        )

        PaulincheCommandExecutor.execute(.clearFocusedField, state: &state)

        let cell = state.song.patterns[0].rows[4].cells[2]
        XCTAssertEqual(cell.note, Note(.a, octave: 3))
        XCTAssertEqual(cell.instrument, 5)
        XCTAssertNil(cell.volume)
        XCTAssertEqual(cell.effect, EffectCommand(code: "F", argument: 0x02))
        XCTAssertEqual(cell.amigaPeriod, 214)
        XCTAssertEqual(state.cursor.row, 6)
    }

    func testClearFocusedNotePreservesOtherCellFieldsAndAdvancesCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.cursor.channel = 2
        state.cursor.field = .note
        state.stepSize = 2
        state.song.patterns[0].rows[4].cells[2] = PatternCell(
            note: Note(.a, octave: 3),
            instrument: 5,
            volume: 32,
            effect: EffectCommand(code: "F", argument: 0x02),
            amigaPeriod: 214
        )
        state.song.patterns[0].rows[4].cells[1] = PatternCell(note: Note(.c, octave: 4))

        PaulincheCommandExecutor.execute(.clearFocusedField, state: &state)

        let cell = state.song.patterns[0].rows[4].cells[2]
        XCTAssertNil(cell.note)
        XCTAssertEqual(cell.instrument, 5)
        XCTAssertEqual(cell.volume, 32)
        XCTAssertEqual(cell.effect, EffectCommand(code: "F", argument: 0x02))
        XCTAssertNil(cell.amigaPeriod)
        XCTAssertFalse(state.song.patterns[0].rows[4].cells[1].isEmpty)
        XCTAssertEqual(state.cursor.row, 6)
    }

    func testNudgeCellRowsMovesWholeCellAndCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.cursor.channel = 2
        let source = PatternCell(
            note: Note(.a, octave: 3),
            instrument: 5,
            volume: 47,
            effect: EffectCommand(code: "F", argument: 0x02),
            amigaPeriod: 214
        )
        state.song.patterns[0].rows[4].cells[2] = source
        state.song.patterns[0].rows[5].cells[2] = PatternCell(note: Note(.c, octave: 4), instrument: 1)

        PaulincheCommandExecutor.execute(.nudgeCellRows, payload: .integer(1), state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[4].cells[2].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[5].cells[2], source)
        XCTAssertEqual(state.cursor.row, 5)
    }

    func testNudgeCellRowsDoesNothingAtPatternBoundary() {
        var state = PaulincheAppState()
        let source = PatternCell(note: Note(.a, octave: 3), instrument: 5)
        state.song.patterns[0].rows[0].cells[0] = source

        PaulincheCommandExecutor.execute(.nudgeCellRows, payload: .integer(-1), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0], source)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testNudgeCellRowsMovesMultiChannelRectangleAtomically() {
        var state = PaulincheAppState()
        let upperLeft = PatternCell(note: Note(.c, octave: 4), instrument: 1)
        let lowerLeft = PatternCell(note: Note(.d, octave: 4), instrument: 2)
        let lowerRight = PatternCell(
            note: Note(.e, octave: 4),
            instrument: 3,
            effect: EffectCommand(code: "F", argument: 0x06)
        )
        state.song.patterns[0].rows[2].cells[1] = upperLeft
        state.song.patterns[0].rows[3].cells[1] = lowerLeft
        state.song.patterns[0].rows[3].cells[2] = lowerRight
        state.song.patterns[0].rows[4].cells[2] = PatternCell(note: Note(.a, octave: 2), instrument: 7)
        PaulincheCommandExecutor.execute(
            .setPatternEventSelection,
            payload: .patternEventSelection(PatternEventSelection(
                anchorRow: 2,
                headRow: 4,
                channelScope: .channels(anchor: 1, head: 2)
            )),
            state: &state
        )

        PaulincheCommandExecutor.execute(.nudgeCellRows, payload: .integer(1), state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[2].cells[1].isEmpty)
        XCTAssertTrue(state.song.patterns[0].rows[2].cells[2].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1], upperLeft)
        XCTAssertTrue(state.song.patterns[0].rows[3].cells[2].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[1], lowerLeft)
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[2], lowerRight)
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(
            anchorRow: 3,
            headRow: 5,
            channelScope: .channels(anchor: 1, head: 2)
        ))
        XCTAssertEqual(state.cursor.row, 5)
        XCTAssertEqual(state.cursor.channel, 2)
    }

    func testMovePatternCellMovesSelectedRectangleAcrossChannels() {
        var state = PaulincheAppState()
        let upperLeft = PatternCell(note: Note(.c, octave: 3), instrument: 1)
        let upperRight = PatternCell(note: Note(.e, octave: 3), instrument: 2)
        let lowerLeft = PatternCell(note: Note(.g, octave: 3), instrument: 3)
        let lowerRight = PatternCell(note: Note(.b, octave: 3), instrument: 4)
        state.song.patterns[0].rows[6].cells[1] = upperLeft
        state.song.patterns[0].rows[6].cells[2] = upperRight
        state.song.patterns[0].rows[7].cells[1] = lowerLeft
        state.song.patterns[0].rows[7].cells[2] = lowerRight
        state.song.patterns[0].rows[6].cells[0] = PatternCell(note: Note(.a, octave: 2), instrument: 7)
        PaulincheCommandExecutor.execute(
            .setPatternEventSelection,
            payload: .patternEventSelection(PatternEventSelection(
                anchorRow: 6,
                headRow: 8,
                channelScope: .channels(anchor: 2, head: 1)
            )),
            state: &state
        )

        PaulincheCommandExecutor.execute(
            .movePatternCell,
            payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: state.cursor.row,
                sourceChannel: state.cursor.channel,
                destinationRow: state.cursor.row,
                destinationChannel: state.cursor.channel - 1
            )),
            state: &state
        )

        XCTAssertEqual(state.song.patterns[0].rows[6].cells[0], upperLeft)
        XCTAssertEqual(state.song.patterns[0].rows[6].cells[1], upperRight)
        XCTAssertTrue(state.song.patterns[0].rows[6].cells[2].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[7].cells[0], lowerLeft)
        XCTAssertEqual(state.song.patterns[0].rows[7].cells[1], lowerRight)
        XCTAssertTrue(state.song.patterns[0].rows[7].cells[2].isEmpty)
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(
            anchorRow: 6,
            headRow: 8,
            channelScope: .channels(anchor: 1, head: 0)
        ))
        XCTAssertEqual(state.cursor.row, 8)
        XCTAssertEqual(state.cursor.channel, 0)
    }

    func testSelectedRectangleMoveDoesNothingWhenAnyEdgeWouldLeavePattern() {
        var state = PaulincheAppState()
        let upperLeft = PatternCell(note: Note(.c, octave: 4), instrument: 1)
        let lowerRight = PatternCell(note: Note(.e, octave: 4), instrument: 2)
        state.song.patterns[0].rows[0].cells[0] = upperLeft
        state.song.patterns[0].rows[1].cells[1] = lowerRight
        let selection = PatternEventSelection(
            anchorRow: 0,
            headRow: 2,
            channelScope: .channels(anchor: 0, head: 1)
        )
        PaulincheCommandExecutor.execute(
            .setPatternEventSelection,
            payload: .patternEventSelection(selection),
            state: &state
        )
        let cursor = state.cursor

        PaulincheCommandExecutor.execute(.nudgeCellRows, payload: .integer(-1), state: &state)
        PaulincheCommandExecutor.execute(
            .movePatternCell,
            payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: state.cursor.row,
                sourceChannel: state.cursor.channel,
                destinationRow: state.cursor.row,
                destinationChannel: state.cursor.channel - 1
            )),
            state: &state
        )

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0], upperLeft)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1], lowerRight)
        XCTAssertEqual(state.selectedPatternEvents, selection)
        XCTAssertEqual(state.cursor, cursor)
    }

    func testMovePatternCellMovesWholeCellAcrossRowsAndChannels() {
        var state = PaulincheAppState()
        state.cursor = TrackerCursor(row: 3, channel: 1, field: .volume)
        let source = PatternCell(
            note: Note(.fSharp, octave: 3),
            instrument: 4,
            volume: 52,
            effect: EffectCommand(code: "A", argument: 0x0F),
            amigaPeriod: 180
        )
        state.song.patterns[0].rows[3].cells[1] = source
        state.song.patterns[0].rows[8].cells[3] = PatternCell(note: Note(.c, octave: 2), instrument: 0)

        PaulincheCommandExecutor.execute(
            .movePatternCell,
            payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: 3,
                sourceChannel: 1,
                destinationRow: 8,
                destinationChannel: 3
            )),
            state: &state
        )

        XCTAssertTrue(state.song.patterns[0].rows[3].cells[1].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[8].cells[3], source)
        XCTAssertEqual(state.cursor.row, 8)
        XCTAssertEqual(state.cursor.channel, 3)
        XCTAssertEqual(state.cursor.field, .volume)
    }

    func testMovePatternCellDoesNotEraseAnEmptySourceOrMoveToItself() {
        var state = PaulincheAppState()
        let destination = PatternCell(note: Note(.e, octave: 4), instrument: 2)
        state.song.patterns[0].rows[2].cells[2] = destination

        PaulincheCommandExecutor.execute(
            .movePatternCell,
            payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: 1,
                sourceChannel: 1,
                destinationRow: 2,
                destinationChannel: 2
            )),
            state: &state
        )
        PaulincheCommandExecutor.execute(
            .movePatternCell,
            payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: 2,
                sourceChannel: 2,
                destinationRow: 2,
                destinationChannel: 2
            )),
            state: &state
        )

        XCTAssertEqual(state.song.patterns[0].rows[2].cells[2], destination)
    }

    func testClearPatternEventRangeClearsSelectedCellsOnly() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        state.song.patterns[0].rows[1].cells[1] = PatternCell(note: Note(.d, octave: 4), effect: EffectCommand(code: "F", argument: 6))
        state.song.patterns[0].rows[0].cells[2] = PatternCell(note: Note(.e, octave: 4), instrument: 1)
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 0, headRow: 2, channelScope: .channel(1))

        PaulincheCommandExecutor.execute(.clearPatternEventRange, state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[1].isEmpty)
        XCTAssertTrue(state.song.patterns[0].rows[1].cells[1].isEmpty)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[2].note, Note(.e, octave: 4))
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(anchorRow: 0, headRow: 2, channelScope: .channel(1)))
    }

    func testClearCurrentPatternPreservesItsIdentityLengthAndOtherPatterns() {
        var state = PaulincheAppState()
        state.song.patterns[0].name = "Shared Verse"
        state.song.patterns[0].setRowCount(32, channelCount: state.song.channelCount)
        state.song.patterns[0].rows[3].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let other = Pattern(id: 7, name: "Other", rowCount: 16, channelCount: state.song.channelCount)
        state.song.patterns.append(other)
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 1, headRow: 4, channelScope: .channel(1))

        PaulincheCommandExecutor.execute(.clearCurrentPattern, state: &state)

        XCTAssertEqual(state.song.patterns[0].id, Pattern.defaultID)
        XCTAssertEqual(state.song.patterns[0].name, "Shared Verse")
        XCTAssertEqual(state.song.patterns[0].rows.count, 32)
        XCTAssertTrue(state.song.patterns[0].rows.allSatisfy { row in row.cells.allSatisfy(\.isEmpty) })
        XCTAssertEqual(state.song.patterns[1], other)
        XCTAssertNil(state.selectedPatternEvents)
    }

    func testRectangularPatternEventSelectionContainsOnlyItsRowsAndChannels() {
        let selection = PatternEventSelection(
            anchorRow: 5,
            headRow: 2,
            channelScope: .channels(anchor: 3, head: 1)
        )

        XCTAssertEqual(selection.rowRange(rowCount: 64), 2..<5)
        XCTAssertEqual(selection.channelScope.channelRange(channelCount: 4), 1...3)
        XCTAssertTrue(selection.contains(row: 3, channel: 2, rowCount: 64, channelCount: 4))
        XCTAssertFalse(selection.contains(row: 5, channel: 2, rowCount: 64, channelCount: 4))
        XCTAssertFalse(selection.contains(row: 3, channel: 0, rowCount: 64, channelCount: 4))
    }

    func testSelectPatternRowsToBoundaryIncludesCurrentRowOnCurrentChannel() {
        var state = PaulincheAppState()
        state.cursor.row = 12
        state.cursor.channel = 2
        state.cursor.field = .volume

        PaulincheCommandExecutor.execute(
            .selectPatternRowsToBoundary,
            payload: .integer(-1),
            state: &state
        )

        XCTAssertEqual(
            state.selectedPatternEvents,
            PatternEventSelection(anchorRow: 13, headRow: 0, channelScope: .channel(2))
        )
        XCTAssertEqual(state.selectedPatternEvents?.rowRange(rowCount: 64), 0..<13)
        XCTAssertEqual(state.cursor.row, 0)
        XCTAssertEqual(state.cursor.channel, 2)

        state.cursor.row = 12
        PaulincheCommandExecutor.execute(
            .selectPatternRowsToBoundary,
            payload: .integer(1),
            state: &state
        )

        XCTAssertEqual(
            state.selectedPatternEvents,
            PatternEventSelection(anchorRow: 12, headRow: 64, channelScope: .channel(2))
        )
        XCTAssertEqual(state.selectedPatternEvents?.rowRange(rowCount: 64), 12..<64)
        XCTAssertEqual(state.cursor.row, 63)
        XCTAssertEqual(state.cursor.channel, 2)
    }

    func testSelectPatternChannelEventsSelectsEveryRowInRequestedChannel() {
        var state = PaulincheAppState()
        state.cursor.row = 12
        state.cursor.channel = 0
        state.cursor.field = .volume
        state.selectedPatternColumn = PatternColumnSelection(channel: 0, field: .volume)

        PaulincheCommandExecutor.execute(
            .selectPatternChannelEvents,
            payload: .integer(2),
            state: &state
        )

        XCTAssertEqual(
            state.selectedPatternEvents,
            PatternEventSelection(anchorRow: 0, headRow: 64, channelScope: .channel(2))
        )
        XCTAssertEqual(state.selectedPatternEvents?.rowRange(rowCount: 64), 0..<64)
        XCTAssertNil(state.selectedPatternColumn)
        XCTAssertEqual(state.cursor.row, 63)
        XCTAssertEqual(state.cursor.channel, 2)
        XCTAssertEqual(state.cursor.field, .note)
    }

    func testClearPatternChannelEventsClearsOnlyRequestedChannel() {
        var state = PaulincheAppState()
        for row in [0, 63] {
            state.song.patterns[0].rows[row].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
            state.song.patterns[0].rows[row].cells[2] = PatternCell(note: Note(.d, octave: 4), instrument: 1)
        }

        PaulincheCommandExecutor.execute(
            .clearPatternChannelEvents,
            payload: .integer(1),
            state: &state
        )

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[1].isEmpty)
        XCTAssertTrue(state.song.patterns[0].rows[63].cells[1].isEmpty)
        XCTAssertFalse(state.song.patterns[0].rows[0].cells[2].isEmpty)
        XCTAssertFalse(state.song.patterns[0].rows[63].cells[2].isEmpty)
        XCTAssertEqual(
            state.selectedPatternEvents,
            PatternEventSelection(anchorRow: 0, headRow: 64, channelScope: .channel(1))
        )
    }

    func testClearPatternEventRangeClearsRectangularSelectionOnly() {
        var state = PaulincheAppState()
        for row in 3...4 {
            for channel in 0..<4 {
                state.song.patterns[0].rows[row].cells[channel] = PatternCell(
                    note: Note(.c, octave: 3 + channel),
                    instrument: channel
                )
            }
        }
        state.selectedPatternEvents = PatternEventSelection(
            anchorRow: 3,
            headRow: 5,
            channelScope: .channels(anchor: 1, head: 2)
        )

        PaulincheCommandExecutor.execute(.clearPatternEventRange, state: &state)

        for row in 3...4 {
            XCTAssertFalse(state.song.patterns[0].rows[row].cells[0].isEmpty)
            XCTAssertTrue(state.song.patterns[0].rows[row].cells[1].isEmpty)
            XCTAssertTrue(state.song.patterns[0].rows[row].cells[2].isEmpty)
            XCTAssertFalse(state.song.patterns[0].rows[row].cells[3].isEmpty)
        }
    }

    func testPastePatternEventBlockStartsAtSelectionHeadAndAdvancesSelection() {
        var state = PaulincheAppState()
        state.cursor.channel = 1
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 0, headRow: 2, channelScope: .channel(1))
        let block = PatternEventBlock(rows: [
            [PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 32, effect: EffectCommand(code: "F", argument: 6))],
            [PatternCell(note: Note(.d, octave: 4), instrument: 1, volume: 28, effect: EffectCommand(code: "A", argument: 3))],
        ])

        PaulincheCommandExecutor.execute(.pastePatternEventBlock, payload: .patternEventBlock(block), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].instrument, 0)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].volume, 32)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].effect, EffectCommand(code: "F", argument: 6))
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1].note, Note(.d, octave: 4))
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(anchorRow: 2, headRow: 4, channelScope: .channel(1)))
        XCTAssertEqual(state.cursor.row, 4)

        PaulincheCommandExecutor.execute(.pastePatternEventBlock, payload: .patternEventBlock(block), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[4].cells[1].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[5].cells[1].note, Note(.d, octave: 4))
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(anchorRow: 4, headRow: 6, channelScope: .channel(1)))
        XCTAssertEqual(state.cursor.row, 6)
    }

    func testPastePatternEventBlockCanReplaceAllChannels() {
        var state = PaulincheAppState()
        state.cursor.row = 8
        state.song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.a, octave: 3))
        state.song.patterns[0].rows[8].cells[1] = PatternCell(note: Note(.b, octave: 3))
        let block = PatternEventBlock(rows: [[
            PatternCell(note: Note(.c, octave: 4), effect: EffectCommand(code: "0", argument: 0x37)),
            PatternCell(note: Note(.d, octave: 4), instrument: 2),
            PatternCell(note: Note(.e, octave: 4), volume: 44),
            PatternCell(note: Note(.f, octave: 4), effect: EffectCommand(code: "C", argument: 24)),
        ]])

        PaulincheCommandExecutor.execute(.pastePatternEventBlock, payload: .patternEventBlock(block), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[8].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[8].cells[1].note, Note(.d, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[8].cells[2].note, Note(.e, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[8].cells[3].note, Note(.f, octave: 4))
        XCTAssertEqual(state.selectedPatternEvents, PatternEventSelection(anchorRow: 8, headRow: 9, channelScope: .allChannels))
    }

    func testPastePatternEventBlockRelocatesItsChannelRectangle() {
        var state = PaulincheAppState()
        state.cursor.row = 12
        state.cursor.channel = 0
        let block = PatternEventBlock(rows: [
            [
                PatternCell(note: Note(.c, octave: 4), instrument: 2),
                PatternCell(note: Note(.e, octave: 4), instrument: 3),
            ],
            [
                PatternCell(effect: EffectCommand(code: "A", argument: 0x03)),
                PatternCell(note: Note(.g, octave: 4), instrument: 3),
            ],
        ])

        PaulincheCommandExecutor.execute(.pastePatternEventBlock, payload: .patternEventBlock(block), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[12].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[12].cells[1].note, Note(.e, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[13].cells[0].effect, EffectCommand(code: "A", argument: 0x03))
        XCTAssertEqual(state.song.patterns[0].rows[13].cells[1].note, Note(.g, octave: 4))
        XCTAssertTrue(state.song.patterns[0].rows[12].cells[2].isEmpty)
        XCTAssertEqual(
            state.selectedPatternEvents,
            PatternEventSelection(anchorRow: 12, headRow: 14, channelScope: .channels(anchor: 0, head: 1))
        )
        XCTAssertEqual(state.cursor.channel, 0)
        XCTAssertEqual(state.cursor.row, 14)
    }

    func testCursorFieldNavigationAndFocusedAdjustmentEditCellFields() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.cursorFieldRight, state: &state)
        XCTAssertEqual(state.cursor.field, .instrument)

        PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(4), state: &state)
        PaulincheCommandExecutor.execute(.selectField, payload: .integer(TrackerField.volume.rawValue), state: &state)
        PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(-12), state: &state)
        PaulincheCommandExecutor.execute(.selectField, payload: .integer(TrackerField.effectCommand.rawValue), state: &state)
        PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(10), state: &state)
        PaulincheCommandExecutor.execute(.selectField, payload: .integer(TrackerField.effectArgument.rawValue), state: &state)
        PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(15), state: &state)

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.instrument, 4)
        XCTAssertEqual(cell.volume, 52)
        XCTAssertEqual(cell.effect, EffectCommand(code: "A", argument: 15))

        PaulincheCommandExecutor.execute(.cursorFieldRight, state: &state)
        XCTAssertEqual(state.cursor.field, .effectArgument)
        PaulincheCommandExecutor.execute(.cursorFieldLeft, state: &state)
        XCTAssertEqual(state.cursor.field, .effectCommand)
    }

    func testSetSampleOffsetEffectStoresExactFrameOnFocusedCell() {
        var state = PaulincheAppState()
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 0, headRow: 1, channelScope: .channel(0))

        PaulincheCommandExecutor.execute(.setSampleOffsetEffect, payload: .integer(42_500), state: &state)

        let effect = state.song.patterns[0].rows[0].cells[0].effect
        XCTAssertEqual(effect?.code, "9")
        XCTAssertEqual(effect?.exactSampleOffsetFrame, 42_500)
        XCTAssertEqual(effect?.sampleOffsetFrame, 42_500)
        XCTAssertEqual(effect?.argument, EffectCommand.compatibleSampleOffsetArgument(forFrame: 42_500))
        XCTAssertEqual(state.cursor.field, .effectCommand)
        XCTAssertNil(state.selectedPatternEvents)
    }

    func testApplyPatternCompositionCommandAppliesPlan() throws {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0)
        state.song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: state.song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )

        PaulincheCommandExecutor.execute(
            .applyPatternComposition,
            payload: .patternCompositionPlan(plan),
            state: &state
        )

        XCTAssertEqual(state.song.patterns[0].rows[1].cells[0].note, Note(.c, octave: 4))
        let exactRate = Double(Note(.c, octave: 2).amigaPeriod - Note(.c, octave: 4).amigaPeriod) / 35
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[0].effect?.code, EffectCommand.preciseTonePortamentoCode)
        XCTAssertEqual(
            state.song.patterns[0].rows[1].cells[0].effect?.argument,
            EffectCommand.encodedTonePortamentoRateArgument(exactRate)
        )
        XCTAssertEqual(state.song.patterns[0].rows[7].cells[0].effect?.argument, 0)
        XCTAssertEqual(state.song.patterns[0].rows[8].cells[0].effect?.argument, 0)
        XCTAssertEqual(
            state.song.patterns[0].rows[8].cells[0].effect?.exactTonePortamentoRate ?? 0,
            exactRate,
            accuracy: 0.000_001
        )
    }

    func testApplyPatternContinuationCommandAppliesPlanAndAdvancesCursor() throws {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        state.song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.e, octave: 3))
        state.cursor.row = 4
        state.selectedPatternEvents = PatternEventSelection(
            anchorRow: 4,
            headRow: 8,
            channelScope: .channel(0)
        )
        let plan = try PatternContinuationTools.plan(
            in: state.song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0),
            targetRows: 4..<8
        )

        PaulincheCommandExecutor.execute(
            .applyPatternContinuation,
            payload: .patternContinuationPlan(plan),
            state: &state
        )

        for edit in plan.edits {
            XCTAssertEqual(state.song.patterns[0].rows[edit.row].cells[edit.channel], edit.replacementCell)
        }
        XCTAssertEqual(state.cursor.row, 8)
        XCTAssertNil(state.selectedPatternEvents)
    }

    func testPatternColumnSelectionDefaultsToNoneAndToggles() {
        var state = PaulincheAppState()
        XCTAssertNil(state.selectedPatternColumn)

        let instrumentColumn = PatternColumnSelection(channel: 1, field: .instrument)
        PaulincheCommandExecutor.execute(
            .togglePatternColumnSelection,
            payload: .patternColumnSelection(instrumentColumn),
            state: &state
        )

        XCTAssertEqual(state.selectedPatternColumn, instrumentColumn)
        XCTAssertEqual(state.cursor.channel, 0)
        XCTAssertEqual(state.cursor.field, .note)

        PaulincheCommandExecutor.execute(
            .togglePatternColumnSelection,
            payload: .patternColumnSelection(instrumentColumn),
            state: &state
        )

        XCTAssertNil(state.selectedPatternColumn)

        let volumeColumn = PatternColumnSelection(channel: 2, field: .volume)
        PaulincheCommandExecutor.execute(
            .togglePatternColumnSelection,
            payload: .patternColumnSelection(instrumentColumn),
            state: &state
        )
        PaulincheCommandExecutor.execute(
            .togglePatternColumnSelection,
            payload: .patternColumnSelection(volumeColumn),
            state: &state
        )

        XCTAssertEqual(state.selectedPatternColumn, volumeColumn)
    }

    func testReplaceSelectedPatternInstrumentColumnUsesSelectedInstrumentAsColumnScope() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableEditor.generatedInstrument(name: "Lead", waveform: .pulse)),
            .wavetable(WavetableEditor.generatedInstrument(name: "Bass", waveform: .triangle)),
            .wavetable(WavetableEditor.generatedInstrument(name: "Pad", waveform: .saw))
        ]
        state.selectedInstrument = 2
        state.selectedPatternColumn = PatternColumnSelection(channel: 1, field: .instrument)
        state.song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        state.song.patterns[0].rows[1].cells[1] = PatternCell(note: Note(.d, octave: 4))
        state.song.patterns[0].rows[2].cells[1] = PatternCell(note: Note(.e, octave: 4), instrument: 1, volume: 42)
        state.song.patterns[0].rows[3].cells[0] = PatternCell(note: Note(.f, octave: 4), instrument: 1)

        PaulincheCommandExecutor.execute(.replaceSelectedPatternInstrumentColumn, state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].instrument, 2)
        XCTAssertNil(state.song.patterns[0].rows[1].cells[1].instrument)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].instrument, 2)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].volume, 42)
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[0].instrument, 1)
        XCTAssertEqual(state.selectedPatternColumn, PatternColumnSelection(channel: 1, field: .instrument))
    }

    func testReplaceSelectedPatternInstrumentColumnIgnoresNonInstrumentColumnSelection() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableEditor.generatedInstrument(name: "Lead", waveform: .pulse)),
            .wavetable(WavetableEditor.generatedInstrument(name: "Bass", waveform: .triangle))
        ]
        state.selectedInstrument = 1
        state.selectedPatternColumn = PatternColumnSelection(channel: 0, field: .volume)
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        PaulincheCommandExecutor.execute(.replaceSelectedPatternInstrumentColumn, state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].instrument, 0)
    }

    func testNudgeNoteColumnRowsWrapsAndCarriesInstrumentVolumeAndPeriod() {
        var state = PaulincheAppState()
        state.song = PaulincheSong(
            patterns: [Pattern(id: Pattern.defaultID, rowCount: 4, channelCount: 4)]
        )
        state.selectedPatternColumn = PatternColumnSelection(channel: 1, field: .note)
        state.song.patterns[0].rows[0].cells[1] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 10,
            effect: EffectCommand(code: "A", argument: 1),
            amigaPeriod: 428
        )
        state.song.patterns[0].rows[1].cells[1] = PatternCell(
            note: Note(.d, octave: 4),
            instrument: 1,
            volume: 20,
            effect: EffectCommand(code: "B", argument: 2),
            amigaPeriod: 381
        )
        state.song.patterns[0].rows[2].cells[1] = PatternCell(effect: EffectCommand(code: "C", argument: 3))
        state.song.patterns[0].rows[3].cells[1] = PatternCell(
            note: Note(.e, octave: 4),
            instrument: 2,
            volume: 30,
            effect: EffectCommand(code: "D", argument: 4),
            amigaPeriod: 339
        )

        PaulincheCommandExecutor.execute(.nudgeNoteColumnRows, payload: .integer(1), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].note, Note(.e, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].instrument, 2)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].volume, 30)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].amigaPeriod, 339)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].instrument, 0)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].volume, 10)
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].amigaPeriod, 428)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].note, Note(.d, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].instrument, 1)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].volume, 20)
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].amigaPeriod, 381)
        XCTAssertNil(state.song.patterns[0].rows[3].cells[1].note)
        XCTAssertNil(state.song.patterns[0].rows[3].cells[1].instrument)
        XCTAssertNil(state.song.patterns[0].rows[3].cells[1].volume)
        XCTAssertNil(state.song.patterns[0].rows[3].cells[1].amigaPeriod)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].effect, EffectCommand(code: "A", argument: 1))
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].effect, EffectCommand(code: "B", argument: 2))
        XCTAssertEqual(state.song.patterns[0].rows[2].cells[1].effect, EffectCommand(code: "C", argument: 3))
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1].effect, EffectCommand(code: "D", argument: 4))

        PaulincheCommandExecutor.execute(.nudgeNoteColumnRows, payload: .integer(-1), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].note, Note(.d, octave: 4))
        XCTAssertNil(state.song.patterns[0].rows[2].cells[1].note)
        XCTAssertEqual(state.song.patterns[0].rows[3].cells[1].note, Note(.e, octave: 4))
    }

    func testNudgeNoteColumnRowsIgnoresNonNoteColumnSelection() {
        var state = PaulincheAppState()
        state.selectedPatternColumn = PatternColumnSelection(channel: 0, field: .volume)
        state.cursor = TrackerCursor(channel: 1, field: .note)
        state.song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 10)
        state.song.patterns[0].rows[1].cells[1] = PatternCell(note: Note(.d, octave: 4), instrument: 1, volume: 20)

        PaulincheCommandExecutor.execute(.nudgeNoteColumnRows, payload: .integer(1), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[1].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[0].rows[1].cells[1].note, Note(.d, octave: 4))
    }

    func testAppendPatternCommandAddsOrderAndMovesCursor() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.appendPattern, state: &state)

        XCTAssertEqual(state.song.patterns.map(\.id), [0, 1])
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 1])
        XCTAssertEqual(state.cursor.order, 1)
    }

    func testClearArrangementCanKeepPatternData() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        state.song.patterns[1].rows[0].cells[0] = PatternCell(note: Note(.d, octave: 4))
        state.cursor.order = 1
        state.cursor.row = 12

        PaulincheCommandExecutor.execute(.clearArrangement, payload: .boolean(false), state: &state)

        XCTAssertEqual(state.song.patterns.map(\.id), [0, 1, 2])
        XCTAssertEqual(state.song.orders.map(\.patternID), [2])
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(state.song.patterns[1].rows[0].cells[0].note, Note(.d, octave: 4))
        XCTAssertTrue(state.song.patterns[2].rows[0].cells[0].isEmpty)
        XCTAssertEqual(state.cursor.order, 0)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testClearArrangementCanDeletePatternData() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        state.song.patterns[1].rows[0].cells[0] = PatternCell(note: Note(.d, octave: 4))
        state.cursor.order = 1
        state.cursor.row = 12

        PaulincheCommandExecutor.execute(.clearArrangement, payload: .boolean(true), state: &state)

        XCTAssertEqual(state.song.patterns.map(\.id), [0])
        XCTAssertEqual(state.song.orders.map(\.patternID), [0])
        XCTAssertTrue(state.song.patterns[0].rows[0].cells[0].isEmpty)
        XCTAssertEqual(state.cursor.order, 0)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testMoveOrderCommandReordersArbitraryOrder() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 2, in: &state.song)
        state.cursor.order = 0
        state.cursor.row = 12

        PaulincheCommandExecutor.execute(.moveOrder, payload: .orderMove(MoveOrderPayload(source: 0, destination: 2)), state: &state)

        XCTAssertEqual(state.song.orders.map(\.patternID), [1, 2, 0, 3])
        XCTAssertEqual(state.cursor.order, 2)
        XCTAssertEqual(state.cursor.row, 0)
    }

    private func makeFourOrderState() -> PaulincheAppState {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 2, in: &state.song)
        return state
    }

    func testRenamePatternSetsAndRestoresDefaultName() {
        var state = makeFourOrderState()
        PaulincheCommandExecutor.execute(
            .renamePattern,
            payload: .patternRename(PatternRenamePayload(patternID: 2, name: "  Bassline ")),
            state: &state
        )
        XCTAssertEqual(state.song.patterns.first { $0.id == 2 }?.name, "Bassline")
        PaulincheCommandExecutor.execute(
            .renamePattern,
            payload: .patternRename(PatternRenamePayload(patternID: 2, name: "   ")),
            state: &state
        )
        XCTAssertEqual(state.song.patterns.first { $0.id == 2 }?.name, "Pattern 2")
    }

    func testDuplicatePatternByIDCopiesWithoutTouchingArrangement() {
        var state = makeFourOrderState()
        state.song.patterns[1].name = "Bassline"
        let ordersBefore = state.song.orders
        PaulincheCommandExecutor.execute(.duplicatePatternByID, payload: .integer(1), state: &state)
        XCTAssertEqual(state.song.orders, ordersBefore)
        XCTAssertEqual(state.song.patterns.count, 5)
        let copy = state.song.patterns.first { $0.id == 4 }
        XCTAssertEqual(copy?.name, "Bassline Copy")
        XCTAssertEqual(copy?.rows, state.song.patterns.first { $0.id == 1 }?.rows)
    }

    func testClearPatternByIDEmptiesRowsKeepingLength() {
        var state = makeFourOrderState()
        state.song.patterns[2].rows[3].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let rowCount = state.song.patterns[2].rows.count
        PaulincheCommandExecutor.execute(.clearPatternByID, payload: .integer(state.song.patterns[2].id), state: &state)
        XCTAssertEqual(state.song.patterns[2].rows.count, rowCount)
        XCTAssertTrue(state.song.patterns[2].rows.allSatisfy { $0.cells.allSatisfy(\.isEmpty) })
    }

    func testDeletePatternByIDRemovesPatternAndItsPositions() {
        var state = makeFourOrderState()
        PaulincheCommandExecutor.execute(.deletePatternByID, payload: .integer(1), state: &state)
        XCTAssertNil(state.song.patterns.first { $0.id == 1 })
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 2, 3])
        XCTAssertEqual(state.song.patterns.count, 3)
    }

    func testDeletePatternByIDCoveringEveryPositionLeavesFreshEmptyOne() {
        var state = PaulincheAppState()
        // A single pattern with content, referenced by every position. After
        // the delete its id is free again, so the fresh survivor may reuse it —
        // what matters is that the survivor is a new, empty pattern.
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        state.song.orders = [OrderEntry(patternID: 0), OrderEntry(patternID: 0)]
        PaulincheCommandExecutor.execute(.deletePatternByID, payload: .integer(0), state: &state)
        XCTAssertEqual(state.song.orders.count, 1)
        XCTAssertEqual(state.song.patterns.count, 1)
        let survivor = state.song.patterns.first { $0.id == state.song.orders[0].patternID }
        XCTAssertNotNil(survivor)
        XCTAssertTrue(survivor?.rows.allSatisfy { $0.cells.allSatisfy(\.isEmpty) } ?? false)
        XCTAssertEqual(state.cursor.order, 0)
    }

    func testDeletePatternsByIDsRemovesEveryPatternAndTheirPositions() {
        var state = makeFourOrderState()
        PaulincheCommandExecutor.execute(.deletePatternsByIDs, payload: .integers([1, 3]), state: &state)
        XCTAssertEqual(state.song.patterns.map(\.id).sorted(), [0, 2])
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 2])
        XCTAssertEqual(state.cursor.order, 0)
    }

    func testDeletePatternsByIDsCoveringEverythingLeavesFreshEmptyOne() {
        var state = makeFourOrderState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        PaulincheCommandExecutor.execute(.deletePatternsByIDs, payload: .integers([0, 1, 2, 3]), state: &state)
        XCTAssertEqual(state.song.patterns.count, 1)
        XCTAssertEqual(state.song.orders.count, 1)
        let survivor = state.song.patterns.first { $0.id == state.song.orders[0].patternID }
        XCTAssertNotNil(survivor)
        XCTAssertTrue(survivor?.rows.allSatisfy { $0.cells.allSatisfy(\.isEmpty) } ?? false)
        XCTAssertEqual(state.cursor.order, 0)
    }

    func testDuplicatePatternsByIDsCopiesEachWithoutTouchingArrangement() {
        var state = makeFourOrderState()
        state.song.patterns[1].name = "Bassline"
        let ordersBefore = state.song.orders
        PaulincheCommandExecutor.execute(.duplicatePatternsByIDs, payload: .integers([1, 2]), state: &state)
        XCTAssertEqual(state.song.orders, ordersBefore)
        XCTAssertEqual(state.song.patterns.count, 6)
        XCTAssertEqual(state.song.patterns.first { $0.id == 4 }?.name, "Bassline Copy")
        XCTAssertEqual(state.song.patterns.first { $0.id == 5 }?.rows, state.song.patterns.first { $0.id == 2 }?.rows)
    }

    func testAppendOrderForPatternAppendsAndMovesCursor() {
        var state = makeFourOrderState()
        PaulincheCommandExecutor.execute(.appendOrderForPattern, payload: .integer(1), state: &state)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 1, 2, 3, 1])
        XCTAssertEqual(state.cursor.order, 4)
        PaulincheCommandExecutor.execute(.appendOrderForPattern, payload: .integer(99), state: &state)
        XCTAssertEqual(state.song.orders.count, 5, "an unknown pattern id appends nothing")
    }

    func testSetOrderSelectionSelectsInclusiveRangeAndMovesCursorToHead() {
        var state = makeFourOrderState()
        PaulincheCommandExecutor.execute(
            .setOrderSelection,
            payload: .orderSelection(OrderRangeSelection(anchorOrder: 1, headOrder: 2)),
            state: &state
        )
        XCTAssertEqual(state.selectedOrders?.orderRange(orderCount: 4), 1...2)
        XCTAssertEqual(state.cursor.order, 2)
    }

    func testSelectOrderClearsRangeSelection() {
        var state = makeFourOrderState()
        state.selectedOrders = OrderRangeSelection(anchorOrder: 0, headOrder: 2)
        PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(3), state: &state)
        XCTAssertNil(state.selectedOrders)
        XCTAssertEqual(state.cursor.order, 3)
    }

    func testDeleteOrderRangeRemovesSelectedPositions() {
        var state = makeFourOrderState()
        state.selectedOrders = OrderRangeSelection(anchorOrder: 1, headOrder: 2)
        PaulincheCommandExecutor.execute(.deleteOrderRange, state: &state)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 3])
        XCTAssertNil(state.selectedOrders)
        XCTAssertEqual(state.cursor.order, 1)
    }

    func testDeleteOrderRangeCoveringEverythingLeavesOneFreshEmptyPosition() {
        var state = makeFourOrderState()
        state.selectedOrders = OrderRangeSelection(anchorOrder: 0, headOrder: 3)
        PaulincheCommandExecutor.execute(.deleteOrderRange, state: &state)
        XCTAssertEqual(state.song.orders.count, 1)
        let survivorID = state.song.orders[0].patternID
        XCTAssertFalse((0...3).contains(survivorID), "the survivor is a fresh pattern, not a spared old position")
        let survivor = state.song.patterns.first { $0.id == survivorID }
        XCTAssertNotNil(survivor)
        XCTAssertTrue(survivor?.rows.allSatisfy { $0.cells.allSatisfy(\.isEmpty) } ?? false, "the surviving position is empty")
        XCTAssertEqual(state.cursor.order, 0)
        XCTAssertNil(state.selectedOrders)
    }

    func testPasteOrdersInsertsReferencesAfterSelection() {
        var state = makeFourOrderState()
        state.selectedOrders = OrderRangeSelection(anchorOrder: 0, headOrder: 1)
        let entries = [OrderEntry(patternID: 5), OrderEntry(patternID: 6)]
        PaulincheCommandExecutor.execute(.pasteOrders, payload: .orders(entries), state: &state)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 1, 5, 6, 2, 3])
        XCTAssertEqual(state.selectedOrders?.orderRange(orderCount: 6), 2...3)
        XCTAssertEqual(state.cursor.order, 3)
    }

    func testDuplicateOrderRangeInsertsCopiesAfterRange() {
        var state = makeFourOrderState()
        state.selectedOrders = OrderRangeSelection(anchorOrder: 1, headOrder: 2)
        PaulincheCommandExecutor.execute(.duplicateOrderRange, state: &state)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 1, 2, 1, 2, 3])
        XCTAssertEqual(state.selectedOrders?.orderRange(orderCount: 6), 3...4)
        XCTAssertEqual(state.cursor.order, 4)
    }

    func testInstrumentSelectionCommandsSkipInvisibleSampleSlots() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .sample(SampleInstrument(
                name: "Empty",
                metadata: SampleMetadata(frameCount: 0, sampleRate: 44_100, channelCount: 1),
                frames: []
            )),
            .wavetable(WavetableEditor.generatedInstrument(name: "Pulse", waveform: .pulse)),
            .sample(SampleInstrument(
                name: "Kick",
                metadata: SampleMetadata(frameCount: 2, sampleRate: 44_100, channelCount: 1),
                frames: [0.0, 0.5]
            )),
        ]

        PaulincheCommandExecutor.execute(.selectNextInstrument, state: &state)
        XCTAssertEqual(state.selectedInstrument, 1)

        PaulincheCommandExecutor.execute(.selectNextInstrument, state: &state)
        XCTAssertEqual(state.selectedInstrument, 2)

        PaulincheCommandExecutor.execute(.selectPreviousInstrument, state: &state)
        XCTAssertEqual(state.selectedInstrument, 1)
    }

    func testCreateSampleInstrumentAddsVisibleEmptySample() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.createSampleInstrument, state: &state)

        XCTAssertEqual(state.song.instruments.count, 1)
        XCTAssertEqual(state.selectedInstrument, 0)
        guard case let .sample(sample) = state.song.instruments[0] else {
            return XCTFail("Expected sample instrument")
        }
        XCTAssertEqual(sample.name, "New Sample")
        XCTAssertEqual(sample.metadata.frameCount, 0)
        XCTAssertTrue(sample.frames.isEmpty)
        XCTAssertEqual(sample.source?.kind, .created)
        XCTAssertTrue(state.song.instruments[0].isVisibleInInstrumentList)
    }

    func testCreateSynthInstrumentAddsWavetableInstrument() {
        var state = PaulincheAppState()

        PaulincheCommandExecutor.execute(.createSynthInstrument, state: &state)

        XCTAssertEqual(state.song.instruments.count, 1)
        XCTAssertEqual(state.selectedInstrument, 0)
        guard case let .wavetable(wavetable) = state.song.instruments[0] else {
            return XCTFail("Expected wavetable instrument")
        }
        XCTAssertEqual(wavetable.name, "New Synth")
        XCTAssertEqual(wavetable.waveform, .pulse)
        XCTAssertTrue(state.song.instruments[0].isVisibleInInstrumentList)
    }

    func testImportSampleInstrumentsAppendsAndSelectsFirstImportedInstrument() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableEditor.generatedInstrument(name: "Existing", waveform: .pulse))
        ]
        state.selectedInstrument = 0
        let sample = SampleInstrument(
            name: "Imported Kick",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 16_574, channelCount: 1),
            frames: [0, 0.5, -0.5, 1],
            source: SampleSource(kind: .importedMOD, sourceID: "1")
        )

        PaulincheCommandExecutor.execute(.importSampleInstruments, payload: .instruments([.sample(sample)]), state: &state)

        XCTAssertEqual(state.song.instruments.map(\.name), ["Existing", "Imported Kick"])
        XCTAssertEqual(state.selectedInstrument, 1)
        XCTAssertEqual(state.song.patterns.count, 1)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0])
    }

    func testDuplicateCurrentPatternInsertsCopyBehindAndFollowsIt() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.f, octave: 4))

        PaulincheCommandExecutor.execute(.duplicateCurrentPattern, state: &state)

        XCTAssertEqual(state.song.patterns.count, 2)
        // Source order keeps its pattern; the copy is inserted directly behind it.
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 1])
        XCTAssertEqual(state.song.patterns[1].rows[0].cells[0].note, Note(.f, octave: 4))
        // Cursor follows the new duplicate.
        XCTAssertEqual(state.cursor.order, 1)
    }

    func testReuseCurrentPatternInsertsLinkedOccurrenceWithoutCopyingPatternData() {
        var state = PaulincheAppState()
        state.song.orders[0].repeatCount = 3
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.f, octave: 4))

        PaulincheCommandExecutor.execute(.reuseCurrentPattern, state: &state)

        XCTAssertEqual(state.song.patterns.count, 1)
        XCTAssertEqual(state.song.orders, [
            OrderEntry(patternID: 0, repeatCount: 3),
            OrderEntry(patternID: 0, repeatCount: 3),
        ])
        XCTAssertEqual(state.cursor.order, 1)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testRotateCurrentPatternRowsWrapsWholeRowsInBothDirections() {
        var state = PaulincheAppState()
        state.song.patterns[0].setRowCount(4, channelCount: state.song.channelCount)
        for row in 0..<4 {
            state.song.patterns[0].rows[row].cells[0] = PatternCell(
                note: Note(midiNote: 60 + row)
            )
        }

        PaulincheCommandExecutor.execute(.rotateCurrentPatternRows, payload: .integer(-1), state: &state)
        XCTAssertEqual(
            state.song.patterns[0].rows.compactMap { $0.cells[0].note?.midiNote },
            [61, 62, 63, 60]
        )

        PaulincheCommandExecutor.execute(.rotateCurrentPatternRows, payload: .integer(1), state: &state)
        XCTAssertEqual(
            state.song.patterns[0].rows.compactMap { $0.cells[0].note?.midiNote },
            [60, 61, 62, 63]
        )
    }

    func testTransposeCurrentPatternIgnoresSelectionAndClearsImportedPeriods() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            amigaPeriod: 214
        )
        state.song.patterns[0].rows[4].cells[2] = PatternCell(note: Note(.g, octave: 4))
        state.selectedPatternEvents = PatternEventSelection(
            anchorRow: 4,
            headRow: 5,
            channelScope: .channel(2)
        )

        PaulincheCommandExecutor.execute(.transposeCurrentPattern, payload: .integer(12), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 5))
        XCTAssertNil(state.song.patterns[0].rows[0].cells[0].amigaPeriod)
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[2].note, Note(.g, octave: 5))
    }

    func testChangeOrderRepeatCountOnlyChangesSelectedArrangementPosition() {
        var state = PaulincheAppState()
        state.song.orders = [
            OrderEntry(patternID: Pattern.defaultID, repeatCount: 2),
            OrderEntry(patternID: Pattern.defaultID, repeatCount: 1),
        ]
        state.cursor.order = 1

        PaulincheCommandExecutor.execute(.changeOrderRepeatCount, payload: .integer(3), state: &state)

        XCTAssertEqual(state.song.orders[0].repeatCount, 2)
        XCTAssertEqual(state.song.orders[1].repeatCount, 4)
        XCTAssertEqual(state.song.patterns.count, 1)
    }

    func testChangePatternLengthChangesByWholeBarsAndClamps() {
        var state = PaulincheAppState()
        XCTAssertEqual(state.song.patterns[0].rows.count, 64)

        PaulincheCommandExecutor.execute(.changePatternLength, payload: .integer(2), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, 96)

        PaulincheCommandExecutor.execute(.changePatternLength, payload: .integer(-100), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, PaulincheConstants.minPatternRows)

        PaulincheCommandExecutor.execute(.changePatternLength, payload: .integer(100), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, PaulincheConstants.maxPatternRows)
    }

    func testChangePatternLengthPreservesContentAndClampsCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 4
        state.setCell(PatternCell(note: Note(.c, octave: 4)))
        let markerCursor = state.cursor
        state.cursor.row = 60

        PaulincheCommandExecutor.execute(.changePatternLength, payload: .integer(-3), state: &state)

        XCTAssertEqual(state.song.patterns[0].rows.count, 16)
        XCTAssertEqual(state.cursor.row, 15)
        XCTAssertEqual(state.cell(at: markerCursor)?.note, Note(.c, octave: 4))
    }

    func testSetPatternLengthSnapsToWholeBarAndClamps() {
        var state = PaulincheAppState()

        // A typed value snaps to the nearest bar.
        PaulincheCommandExecutor.execute(.setPatternLength, payload: .integer(40), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, 48)

        // Out-of-range targets clamp to the bounds.
        PaulincheCommandExecutor.execute(.setPatternLength, payload: .integer(4), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, PaulincheConstants.minPatternRows)

        PaulincheCommandExecutor.execute(.setPatternLength, payload: .integer(9000), state: &state)
        XCTAssertEqual(state.song.patterns[0].rows.count, PaulincheConstants.maxPatternRows)
    }

    func testDuplicatePatternTransposedShiftsPerChannelAndKeepsSource() {
        var state = PaulincheAppState()
        let root = Note(.c, octave: 4)
        state.song.patterns[0].rows[0].cells[0].note = root
        state.song.patterns[0].rows[0].cells[1].note = Note(.e, octave: 4)
        let sourcePatternCount = state.song.patterns.count
        let sourceOrderCount = state.song.orders.count

        PaulincheCommandExecutor.execute(.duplicatePatternTransposed, payload: .channelTransposition([7, 0, 0, 0]), state: &state)

        XCTAssertEqual(state.song.patterns.count, sourcePatternCount + 1)
        XCTAssertEqual(state.song.orders.count, sourceOrderCount + 1)
        XCTAssertEqual(state.cursor.order, 1)

        // The source pattern is untouched by the transposition.
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, root)

        // The copy — referenced by the freshly inserted order — carries the shift
        // only on the requested channel.
        let copyID = state.song.orders[1].patternID
        let copy = state.song.patterns.first { $0.id == copyID }
        XCTAssertEqual(copy?.rows[0].cells[0].note, Note(midiNote: root.midiNote + 7))
        XCTAssertEqual(copy?.rows[0].cells[1].note, Note(.e, octave: 4))
    }

    func testSelectOrderClearsSelectionWhenPatternChanges() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        XCTAssertNotEqual(state.song.orders[0].patternID, state.song.orders[1].patternID)
        state.selectedPatternEvents = PatternEventSelection(anchorRow: 2, headRow: 6, channelScope: .channel(0))

        PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(1), state: &state)

        XCTAssertNil(state.selectedPatternEvents)
    }

    func testSelectOrderKeepsSelectionAcrossPositionsOfSamePattern() {
        var state = PaulincheAppState()
        // Two positions that reference the same pattern id.
        let patternID = state.song.orders[0].patternID
        state.song.orders.append(OrderEntry(patternID: patternID))
        let selection = PatternEventSelection(anchorRow: 2, headRow: 6, channelScope: .channel(0))
        state.selectedPatternEvents = selection

        PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(1), state: &state)

        XCTAssertEqual(state.selectedPatternEvents, selection)
    }
}
