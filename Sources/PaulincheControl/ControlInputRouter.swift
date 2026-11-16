import Foundation
import PaulincheCore

public struct ControlInputRouter: Sendable {
    public init() {}

    /// PAGE jumps by a page along the active mode's primary axis.
    static let rowPageStep = 16
    static let orderPageStep = 8

    public func handle(
        _ event: ControlSurfaceEvent,
        state: inout PaulincheAppState,
        surfaceScene: SurfaceScene? = nil,
        recordingOptions: RecordingOptions = RecordingOptions()
    ) {
        // The active scene's mode picks the primary navigation axis: the pattern
        // grid scrolls rows, the arrangement steps through orders.
        let songMode = surfaceScene?.mode == .song
        switch event {
            case let .button(action, pressed):
                guard pressed else { return }
                handle(action, songMode: songMode, state: &state, surfaceScene: surfaceScene)
            case let .mainEncoder(delta):
                movePrimaryAxis(delta, songMode: songMode, state: &state)
            case let .encoder(index, delta):
                handleEncoder(index: index, delta: delta, songMode: songMode, state: &state)
            case let .encoderTouch(index, touching):
                handleEncoderTouch(index: index, touching: touching, songMode: songMode, state: &state)
            case let .noteOn(note, velocity):
                guard state.playback.isRecording else { return }
                MIDIRecordingBridge.handle(.noteOn(channel: 0, note: note, velocity: velocity), state: &state, options: recordingOptions)
            case let .noteOff(note):
                MIDIRecordingBridge.handle(.noteOff(channel: 0, note: note, velocity: 0), state: &state, options: recordingOptions)
            case .strip, .performancePad, .midiExpression, .encoderDoubleTouch:
                break
        }
    }

    /// Manual movement of the arrangement's selected position must take
    /// ownership away from the live playhead before routing. The app uses this
    /// predicate to pause the real playback engine first; the router then
    /// applies the same input normally, so the initiating detent is never lost.
    public func isArrangementPositionNavigation(
        _ event: ControlSurfaceEvent,
        surfaceScene: SurfaceScene?
    ) -> Bool {
        guard surfaceScene?.mode == .song else { return false }
        switch event {
            case let .mainEncoder(delta):
                return delta != 0
            case let .button(action, pressed):
                guard pressed else { return false }
                return switch action {
                    case .navigate(.up), .navigate(.down), .page,
                         .command(.transportRewind), .command(.transportFastForward):
                        true
                    default:
                        false
                }
            default:
                return false
        }
    }

    private func handle(
        _ action: ControlSurfaceAction,
        songMode: Bool,
        state: inout PaulincheAppState,
        surfaceScene: SurfaceScene?
    ) {
        switch action {
            case let .softKey(index, layer):
                guard let surfaceScene,
                      let action = SurfaceSoftKeyResolver.action(for: index, layer: layer, in: surfaceScene)
                else { return }
                action.execute(state: &state)
            case let .selectInstrument(index):
                PaulincheCommandExecutor.execute(.selectInstrument, payload: .integer(index), state: &state)
            case let .page(direction):
                handlePage(direction, songMode: songMode, state: &state)
            case let .navigate(direction):
                handleNavigation(direction, songMode: songMode, state: &state)
            case let .command(commandID):
                if handleChannelCommand(commandID, songMode: songMode, state: &state) {
                    return
                }
                PaulincheCommandExecutor.execute(commandID, state: &state)
            case .scene, .setNoteInputOctave, .togglePerformancePadLayout,
                 .togglePerformancePadPolyphony, .toggleFixedVelocity, .undo, .redo:
                // These actions require app-owned state or presentation and are
                // consumed before the deterministic state router is invoked.
                break
        }
    }

    /// The primary navigation axis, shared by the 4-D wheel and E1–E4: rows in
    /// the pattern grid, orders in the arrangement.
    private func movePrimaryAxis(_ delta: Int, songMode: Bool, state: inout PaulincheAppState) {
        guard delta != 0 else { return }
        if songMode {
            PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(state.cursor.order + delta), state: &state)
        } else {
            PaulincheCommandExecutor.execute(.moveCursorRows, payload: .integer(delta), state: &state)
        }
    }

    private func handleEncoder(index: Int, delta: Int, songMode: Bool, state: inout PaulincheAppState) {
        guard delta != 0 else { return }
        let step = delta
        switch index {
            case 1...4 where songMode:
                // Arrangement order properties on the left footer (PATTERN/REPEAT/
                // LEN/POS = E1–E4): E2 edits the repeat count, E3 the pattern length
                // (whole bars), E4 slides the selected order through the arrangement
                // (the others make room). Orders are navigated by the 4-D wheel.
                switch index {
                    case 1:
                        PaulincheCommandExecutor.execute(.changeOrderPattern, payload: .integer(step), state: &state)
                    case 2:
                        PaulincheCommandExecutor.execute(.changeOrderRepeatCount, payload: .integer(step), state: &state)
                    case 3:
                        PaulincheCommandExecutor.execute(.changePatternLength, payload: .integer(step), state: &state)
                    case 4:
                        let source = state.cursor.order
                        PaulincheCommandExecutor.execute(.moveOrder, payload: .orderMove(MoveOrderPayload(source: source, destination: source + step)), state: &state)
                    default:
                        break
                }
            case 1...4:
                // Pattern grid: E1–E4 are the channel encoders — rotation moves the
                // cursor row from each channel's physical position.
                PaulincheCommandExecutor.execute(.moveCursorRows, payload: .integer(step), state: &state)
            case 5...8 where songMode:
                // The arrangement's right screen is a read-only pattern preview;
                // E5–E8 carry no footer there.
                break
            case 5:
                focus(.note, state: &state)
                PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(step), state: &state)
            case 6:
                focus(.instrument, state: &state)
                PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(step), state: &state)
            case 7:
                focus(.volume, state: &state)
                PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(step), state: &state)
            case 8:
                focus(.effectCommand, state: &state)
                PaulincheCommandExecutor.execute(.adjustFocusedField, payload: .integer(step), state: &state)
            default:
                break
        }
    }

    private func handleEncoderTouch(index: Int, touching: Bool, songMode: Bool, state: inout PaulincheAppState) {
        guard touching else { return }
        switch index {
            case 1...4 where songMode:
                // Order-property footer is display-only for now; nothing to focus.
                break
            case 1...4:
                // E1–E4 touch selects the channel directly (E1 = channel 0, … E4 = channel 3).
                PaulincheCommandExecutor.execute(.selectChannel, payload: .integer(index - 1), state: &state)
            case 5...8 where songMode:
                break
            case 5:
                focus(.note, state: &state)
            case 6:
                focus(.instrument, state: &state)
            case 7:
                focus(.volume, state: &state)
            case 8:
                focus(.effectCommand, state: &state)
            default:
                break
        }
    }

    /// PAGE ‹/› pages the active mode's primary axis: rows in the pattern grid,
    /// orders in the arrangement. Both commands clamp at their bounds.
    private func handlePage(
        _ pageDirection: ControlSurfacePageDirection,
        songMode: Bool,
        state: inout PaulincheAppState
    ) {
        let direction = pageDirection == .previous ? -1 : 1
        if songMode {
            PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(state.cursor.order + direction * Self.orderPageStep), state: &state)
        } else {
            PaulincheCommandExecutor.execute(.moveCursorRows, payload: .integer(direction * Self.rowPageStep), state: &state)
        }
    }

    /// In the arrangement the 4-D wheel owns the left-screen order list, so its
    /// directional up/down steps orders (not the preview's rows); left/right are
    /// inert in the single-column list. In the pattern grid these fall through to
    /// the cursor moves.
    private func handleNavigation(
        _ direction: ControlSurfaceNavigationDirection,
        songMode: Bool,
        state: inout PaulincheAppState
    ) {
        if songMode {
            switch direction {
                case .up:
                    PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(state.cursor.order - 1), state: &state)
                case .down:
                    PaulincheCommandExecutor.execute(.selectOrder, payload: .integer(state.cursor.order + 1), state: &state)
                case .left, .right:
                    break
            }
            return
        }
        let commandID: PaulincheCommandID = switch direction {
            case .up: .cursorUp
            case .down: .cursorDown
            case .left: .cursorLeft
            case .right: .cursorRight
        }
        PaulincheCommandExecutor.execute(commandID, state: &state)
    }

    private func handleChannelCommand(
        _ commandID: PaulincheCommandID,
        songMode: Bool,
        state: inout PaulincheAppState
    ) -> Bool {
        switch commandID {
            case .toggleChannelMute:
                guard !songMode else { return true }
                PaulincheCommandExecutor.execute(.toggleChannelMute, payload: .integer(state.cursor.channel), state: &state)
                return true
            case .toggleChannelSolo:
                guard !songMode else { return true }
                PaulincheCommandExecutor.execute(.toggleChannelSolo, payload: .integer(state.cursor.channel), state: &state)
                return true
            default:
                return false
        }
    }

    private func focus(_ field: TrackerField, state: inout PaulincheAppState) {
        PaulincheCommandExecutor.execute(.selectField, payload: .integer(field.rawValue), state: &state)
    }
}
