import XCTest
import PaulincheCore
@testable import PaulincheControl

final class ControlInputRouterTests: XCTestCase {
    func testInstrumentShortcutBanksExecuteSelectInstrumentCommand() {
        var state = PaulincheAppState()
        state.song.instruments = (0..<16).map { index in
            .wavetable(WavetableInstrument(name: "Instrument \(index + 1)"))
        }
        let router = ControlInputRouter()

        router.handle(.button(action: .selectInstrument(index: 5), pressed: true), state: &state)
        XCTAssertEqual(state.selectedInstrument, 5)

        router.handle(.button(action: .selectInstrument(index: 10), pressed: true), state: &state)
        XCTAssertEqual(state.selectedInstrument, 10)

        state.song.instruments.removeLast(6)
        router.handle(.button(action: .selectInstrument(index: 15), pressed: true), state: &state)
        XCTAssertEqual(state.selectedInstrument, 10)
    }

    func testTransportButtonExecutesCommand() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.transportPlay), pressed: true), state: &state)

        XCTAssertTrue(state.playback.isPlaying)
    }

    func testClearPatternButtonRoutesThroughTheCommandLayer() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.clearCurrentPattern), pressed: true), state: &state)

        XCTAssertTrue(state.song.patterns[0].rows.allSatisfy { row in row.cells.allSatisfy(\.isEmpty) })
    }

    func testPatternHeldSoftKeyExecutesItsWholePatternPayload() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        state.song.patterns[0].rows[4].cells[2] = PatternCell(note: Note(.g, octave: 4))
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        ControlInputRouter().handle(
            .button(action: .softKey(index: 6, layer: .command), pressed: true),
            state: &state,
            surfaceScene: scene
        )

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 3))
        XCTAssertEqual(state.song.patterns[0].rows[4].cells[2].note, Note(.g, octave: 3))
    }

    func testArrangementHeldReuseSoftKeyInsertsLinkedOccurrence() {
        var state = PaulincheAppState()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(mode: .song)
            )
        )

        ControlInputRouter().handle(
            .button(action: .softKey(index: 2, layer: .command), pressed: true),
            state: &state,
            surfaceScene: scene
        )

        XCTAssertEqual(state.song.patterns.count, 1)
        XCTAssertEqual(state.song.orders.map(\.patternID), [0, 0])
        XCTAssertEqual(state.cursor.order, 1)
    }

    func testPlayStartsPatternAtRowZeroAndShiftPlayStartsAtCursor() {
        var state = PaulincheAppState()
        state.cursor.row = 23
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.transportPlay), pressed: true), state: &state)

        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
        XCTAssertEqual(state.cursor.row, 0)

        router.handle(.button(action: .command(.transportPlay), pressed: true), state: &state)

        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isPaused)
        XCTAssertEqual(state.cursor.row, 0)

        state.cursor.row = 23
        router.handle(.button(action: .command(.transportPlay), pressed: true), state: &state)

        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
        XCTAssertEqual(state.cursor.row, 0)

        router.handle(.button(action: .command(.transportPlay), pressed: true), state: &state)
        state.cursor.row = 23
        router.handle(.button(action: .command(.transportRestartPosition), pressed: true), state: &state)

        XCTAssertTrue(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
        XCTAssertEqual(state.cursor.row, 23)

        router.handle(.button(action: .command(.transportRestartPosition), pressed: true), state: &state)

        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertTrue(state.playback.isPaused)
        XCTAssertEqual(state.cursor.row, 23)
    }

    func testShiftRecordCountInStartsPatternAtRowZero() {
        var state = PaulincheAppState()
        state.cursor.row = 23

        ControlInputRouter().handle(
            .button(action: .command(.transportRecordCountIn), pressed: true),
            state: &state
        )

        XCTAssertEqual(state.cursor.row, 0)
        XCTAssertTrue(state.playback.isRecording)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertFalse(state.playback.isPaused)
    }

    func testRecordButtonTogglesRecordingAndKeybedRecords() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.transportToggleRecord), pressed: true), state: &state)
        router.handle(.noteOn(note: Note(.g, octave: 4), velocity: 100), state: &state)

        XCTAssertTrue(state.playback.isRecording)
        XCTAssertFalse(state.playback.isPlaying)
        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0].note, Note(.g, octave: 4))
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testLiveRecordUsesCursorChannelAndPreservesEffectContext() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        state.playback.isPlaying = true
        state.cursor.channel = 3
        state.selectedInstrument = nil
        state.song.patterns[0].rows[0].cells[3] = PatternCell(
            instrument: 2,
            effect: EffectCommand(code: "F", argument: 6)
        )
        let router = ControlInputRouter()

        router.handle(.noteOn(note: Note(.c, octave: 5), velocity: 96), state: &state)

        XCTAssertTrue(state.song.patterns[0].rows[0].cells[0].isEmpty)
        let cell = state.song.patterns[0].rows[0].cells[3]
        XCTAssertEqual(cell.note, Note(.c, octave: 5))
        XCTAssertEqual(cell.instrument, 2)
        XCTAssertEqual(cell.volume, 48)
        XCTAssertEqual(cell.effect, EffectCommand(code: "F", argument: 6))
        XCTAssertEqual(state.cursor.channel, 3)
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testKeybedRecordCanPreserveExistingCellWhenConfigured() {
        var state = PaulincheAppState()
        state.playback.isRecording = true
        let existing = PatternCell(note: Note(.c, octave: 4), instrument: 1, volume: 12)
        state.song.patterns[0].rows[0].cells[0] = existing
        let router = ControlInputRouter()

        router.handle(
            .noteOn(note: Note(.g, octave: 4), velocity: 100),
            state: &state,
            recordingOptions: RecordingOptions(replaceExistingCells: false)
        )

        XCTAssertEqual(state.song.patterns[0].rows[0].cells[0], existing)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testKeybedDoesNotWritePatternWhenRecordIsOff() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.noteOn(note: Note(.a, octave: 4), velocity: 100), state: &state)

        XCTAssertFalse(state.playback.isRecording)
        XCTAssertNil(state.song.patterns[0].rows[0].cells[0].note)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testEncodersNavigateCursor() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.encoder(index: 1, delta: 1), state: &state)
        router.handle(.encoder(index: 4, delta: -1), state: &state)

        XCTAssertEqual(state.cursor.row, 0)
    }

    func testChannelEncoderTouchSelectsChannelDirectly() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.encoderTouch(index: 1, touching: true), state: &state)
        XCTAssertEqual(state.cursor.channel, 0)

        router.handle(.encoderTouch(index: 4, touching: true), state: &state)
        XCTAssertEqual(state.cursor.channel, 3)

        router.handle(.encoderTouch(index: 2, touching: true), state: &state)
        XCTAssertEqual(state.cursor.channel, 1)
    }

    func testChannelEncoderRotationMovesCursorRows() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.encoder(index: 2, delta: 3), state: &state)
        XCTAssertEqual(state.cursor.row, 3)

        router.handle(.encoder(index: 3, delta: -1), state: &state)
        XCTAssertEqual(state.cursor.row, 2)
    }

    func testSongModeMainEncoderMovesOrdersAndE1E4DoNot() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        // The 4-D wheel steps orders, not rows, in the arrangement.
        router.handle(.mainEncoder(delta: 2), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 2)
        XCTAssertEqual(state.cursor.row, 0)

        // E1–E4 are order-property editors now (left footer), not order navigation.
        router.handle(.encoder(index: 3, delta: -1), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 2)
    }

    func testArrangementPositionNavigationInputsRequestPlaybackPause() {
        let router = ControlInputRouter()
        let songScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                uiState: SurfaceUIState(mode: .song)
            )
        )
        let patternScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )

        XCTAssertTrue(router.isArrangementPositionNavigation(.mainEncoder(delta: 1), surfaceScene: songScene))
        XCTAssertTrue(router.isArrangementPositionNavigation(.button(action: .navigate(.down), pressed: true), surfaceScene: songScene))
        XCTAssertTrue(router.isArrangementPositionNavigation(.button(action: .page(.next), pressed: true), surfaceScene: songScene))
        XCTAssertTrue(router.isArrangementPositionNavigation(.button(action: .command(.transportFastForward), pressed: true), surfaceScene: songScene))

        XCTAssertFalse(router.isArrangementPositionNavigation(.mainEncoder(delta: 0), surfaceScene: songScene))
        XCTAssertFalse(router.isArrangementPositionNavigation(.button(action: .navigate(.down), pressed: false), surfaceScene: songScene))
        XCTAssertFalse(router.isArrangementPositionNavigation(.encoder(index: 1, delta: 1), surfaceScene: songScene))
        XCTAssertFalse(router.isArrangementPositionNavigation(.mainEncoder(delta: 1), surfaceScene: patternScene))
    }

    func testPageButtonsPageRowsInPatternMode() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.button(action: .page(.next), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.row, ControlInputRouter.rowPageStep)
        XCTAssertEqual(state.cursor.order, 0)

        router.handle(.button(action: .page(.previous), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testPageButtonsPageOrdersInSongMode() {
        var state = PaulincheAppState()
        for _ in 0..<12 {
            _ = Arranger.appendEmptyPattern(afterOrder: state.song.orders.count - 1, in: &state.song)
        }
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        router.handle(.button(action: .page(.next), pressed: true), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, ControlInputRouter.orderPageStep)
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testSongModeEncoderThreeEditsPatternLength() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        // E3 (LEN) grows/shrinks the current pattern by whole bars.
        router.handle(.encoder(index: 3, delta: 1), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.song.patterns[0].rows.count, 80)
        router.handle(.encoder(index: 3, delta: -2), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.song.patterns[0].rows.count, 48)
    }

    func testSongModeNavigationButtonsStepOrdersNotRows() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        router.handle(.button(action: .navigate(.down), pressed: true), state: &state, surfaceScene: scene)
        router.handle(.button(action: .navigate(.down), pressed: true), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 2)
        router.handle(.button(action: .navigate(.up), pressed: true), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 1)
        // The 4-D drives the left list, not the preview's rows.
        XCTAssertEqual(state.cursor.row, 0)
    }

    func testPatternModeNavigationButtonsStillMoveTheCursor() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        // No song scene -> pattern mode: navigate down moves the cursor row.
        router.handle(.button(action: .navigate(.down), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.row, 1)
    }

    func testSongModeEncoderTwoEditsOrderRepeatCount() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.cursor.order = 1
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        // REPEAT sits on E2 in the left order-property footer.
        router.handle(.encoder(index: 2, delta: 2), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.song.orders[1].repeatCount, 3)

        router.handle(.encoder(index: 2, delta: -5), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.song.orders[1].repeatCount, 1)

        // PATTERN (E1), LEN (E3), and POS (E4) edit the song.
        let originalPatternID = state.song.orders[1].patternID
        router.handle(.encoder(index: 1, delta: -1), state: &state, surfaceScene: scene)
        XCTAssertNotEqual(state.song.orders[1].patternID, originalPatternID)
    }

    func testSongModeEncoderFourSlidesSelectedOrder() {
        var state = PaulincheAppState()
        // Three distinct patterns so a move is observable by pattern id.
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        let movedPatternID = state.song.orders[0].patternID
        state.cursor.order = 0
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        // POS (E4) slides the selected order forward; the cursor follows it.
        router.handle(.encoder(index: 4, delta: 2), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 2)
        XCTAssertEqual(state.song.orders[2].patternID, movedPatternID)

        // And back.
        router.handle(.encoder(index: 4, delta: -1), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.order, 1)
        XCTAssertEqual(state.song.orders[1].patternID, movedPatternID)
    }

    func testSongModeEncoderTouchDoesNotSelectChannels() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        state.cursor.channel = 2
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        router.handle(.encoderTouch(index: 1, touching: true), state: &state, surfaceScene: scene)
        XCTAssertEqual(state.cursor.channel, 2)
    }

    func testMainEncoderScrollsPatternRowsIndependentOfEditStepSize() {
        var state = PaulincheAppState()
        state.cursor.row = 8
        state.stepSize = 4
        let router = ControlInputRouter()

        router.handle(.mainEncoder(delta: 1), state: &state)
        router.handle(.mainEncoder(delta: -2), state: &state)

        XCTAssertEqual(state.cursor.row, 7)
    }

    func testTransportButtonsMoveBetweenOrders() {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.transportFastForward), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.order, 1)

        router.handle(.button(action: .command(.transportRewind), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.order, 0)
    }

    func testTypedActionsCarryCommandsWithoutNameResolution() {
        for commandID in PaulincheCommandID.allCases {
            XCTAssertEqual(ControlSurfaceAction.command(commandID).commandID, commandID)
        }
        XCTAssertNil(ControlSurfaceAction.undo.commandID)
        XCTAssertNil(ControlSurfaceAction.softKey(index: 0, layer: .base).commandID)
    }

    func testHardwareMuteAndSoloToggleSelectedChannel() {
        var state = PaulincheAppState()
        state.cursor.channel = 2
        let router = ControlInputRouter()

        router.handle(.button(action: .command(.toggleChannelMute), pressed: true), state: &state)
        router.handle(.button(action: .command(.toggleChannelSolo), pressed: true), state: &state)

        XCTAssertEqual(state.playback.mutedChannels, [2])
        XCTAssertEqual(state.playback.soloedChannels, [2])
    }

    func testHardwareMuteAndSoloAreConsumedButDisabledInSongMode() {
        var state = PaulincheAppState()
        state.cursor.channel = 2
        let router = ControlInputRouter()
        let songScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(mode: .song)
            )
        )

        router.handle(.button(action: .command(.toggleChannelMute), pressed: true), state: &state, surfaceScene: songScene)
        router.handle(.button(action: .command(.toggleChannelSolo), pressed: true), state: &state, surfaceScene: songScene)

        XCTAssertTrue(state.playback.mutedChannels.isEmpty)
        XCTAssertTrue(state.playback.soloedChannels.isEmpty)

        let patternScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )
        router.handle(.button(action: .command(.toggleChannelMute), pressed: true), state: &state, surfaceScene: patternScene)
        router.handle(.button(action: .command(.toggleChannelSolo), pressed: true), state: &state, surfaceScene: patternScene)

        XCTAssertEqual(state.playback.mutedChannels, [2])
        XCTAssertEqual(state.playback.soloedChannels, [2])
    }

    func testShiftSoftKeyButtonExecutesShiftLayerAction() {
        var state = PaulincheAppState()
        state.stepSize = 4
        let router = ControlInputRouter()
        var scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        scene.chrome.shiftSoftKeys = [
            SurfaceSoftKey(index: 7, label: "STEP-", commandID: .decreaseStepSize),
        ]

        router.handle(.button(action: .softKey(index: 7, layer: .shift), pressed: true), state: &state, surfaceScene: scene)
        XCTAssertLessThan(state.stepSize, 4)

        // The base slot stays untouched by the shift layer.
        let sizeAfterShift = state.stepSize
        router.handle(.button(action: .softKey(index: 7, layer: .base), pressed: true), state: &state, surfaceScene: scene)
        XCTAssertGreaterThan(state.stepSize, sizeAfterShift)
    }

    func testSoftKeyButtonExecutesCurrentSurfaceSceneAction() {
        var state = PaulincheAppState()
        state.stepSize = 1
        let router = ControlInputRouter()
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        router.handle(.button(action: .softKey(index: 7, layer: .base), pressed: true), state: &state, surfaceScene: scene)

        XCTAssertEqual(state.stepSize, 2)
    }

    func testSoftKeyButtonFallsBackToStaticBindingWithoutSurfaceScene() {
        var state = PaulincheAppState()
        state.stepSize = 1
        let router = ControlInputRouter()

        router.handle(.button(action: .softKey(index: 7, layer: .base), pressed: true), state: &state)

        XCTAssertEqual(state.stepSize, 1)
    }

    func testEncodersEditPatternCellFieldsThroughCommands() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.encoder(index: 5, delta: 1), state: &state)
        router.handle(.encoder(index: 6, delta: 1), state: &state)
        router.handle(.encoder(index: 7, delta: -1), state: &state)
        router.handle(.encoder(index: 8, delta: 1), state: &state)

        let cell = state.song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(cell.note, Note(.cSharp, octave: 4))
        XCTAssertEqual(cell.instrument, 1)
        XCTAssertEqual(cell.volume, 63)
        XCTAssertEqual(cell.effect, EffectCommand(code: "1", argument: 0))
        XCTAssertEqual(state.cursor.field, .effectCommand)
        XCTAssertEqual(state.song.tempo, PaulincheConstants.defaultTempo)
        XCTAssertEqual(state.song.speed, PaulincheConstants.defaultSpeed)
    }

    func testEncoderTouchSelectsVisiblePatternFooterFieldUntilAnotherTouch() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.encoderTouch(index: 6, touching: true), state: &state)
        XCTAssertEqual(state.cursor.field, .instrument)

        router.handle(.encoderTouch(index: 6, touching: false), state: &state)
        XCTAssertEqual(state.cursor.field, .instrument)

        router.handle(.encoderTouch(index: 8, touching: true), state: &state)
        XCTAssertEqual(state.cursor.field, .effectCommand)
    }

    func testAppOwnedActionsAreDeliberatelyIgnoredByTheStateRouter() {
        var state = PaulincheAppState()
        let router = ControlInputRouter()

        router.handle(.button(action: .scene(.pattern), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.field, .note)

        router.handle(.button(action: .setNoteInputOctave(6), pressed: true), state: &state)
        XCTAssertEqual(state.cursor.field, .note)
    }
}
