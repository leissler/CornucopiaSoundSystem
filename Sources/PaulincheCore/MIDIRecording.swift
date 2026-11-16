import Foundation

public enum MIDIChannelMessage: Equatable, Sendable {
    case noteOn(channel: Int, note: Note, velocity: UInt8)
    case noteOff(channel: Int, note: Note, velocity: UInt8)
    case other(status: UInt8, data1: UInt8?, data2: UInt8?)
}

public enum MIDIMessageParser {
    public static func parse(status: UInt8, data1: UInt8? = nil, data2: UInt8? = nil) -> MIDIChannelMessage {
        let messageType = status & 0xf0
        let channel = Int(status & 0x0f)

        switch messageType {
            case 0x80:
                guard let rawNote = data1, let note = Note(midiNote: Int(rawNote)) else {
                    return .other(status: status, data1: data1, data2: data2)
                }
                return .noteOff(channel: channel, note: note, velocity: data2 ?? 0)
            case 0x90:
                guard let rawNote = data1, let note = Note(midiNote: Int(rawNote)) else {
                    return .other(status: status, data1: data1, data2: data2)
                }
                let velocity = data2 ?? 0
                if velocity == 0 {
                    return .noteOff(channel: channel, note: note, velocity: 0)
                }
                return .noteOn(channel: channel, note: note, velocity: velocity)
            default:
                return .other(status: status, data1: data1, data2: data2)
        }
    }

    public static func parse(bytes: [UInt8]) -> MIDIChannelMessage? {
        guard let status = bytes.first else { return nil }
        return parse(
            status: status,
            data1: bytes.indices.contains(1) ? bytes[1] : nil,
            data2: bytes.indices.contains(2) ? bytes[2] : nil
        )
    }
}

public enum MIDIRecordingBridge {
    public static func handle(
        _ message: MIDIChannelMessage,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions()
    ) {
        var context = ChordRecordingContext()
        _ = handle(message, state: &state, options: options, context: &context)
    }

    @discardableResult
    public static func handle(
        _ message: MIDIChannelMessage,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions(),
        eventTime: TimeInterval = 0,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        switch message {
            case let .noteOn(_, note, velocity):
                return PatternRecorder.recordNoteOn(
                    note,
                    velocity: velocity,
                    state: &state,
                    options: options,
                    eventTime: eventTime,
                    context: &context
                )
            case let .noteOff(_, note, _):
                PatternRecorder.recordNoteOff(note, state: &state, options: options, eventTime: eventTime, context: &context)
                return .none
            case .other:
                return .none
        }
    }
}
