import Foundation

/// Which volume sequence and which frequency sequence a triggered note runs.
/// Together they are what a tracker would call the instrument.
struct HippelProgramKey: Hashable, Comparable, CustomStringConvertible {
    var envelope: Int
    var frequency: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.envelope, lhs.frequency) < (rhs.envelope, rhs.frequency)
    }

    var description: String { String(format: "V%02d/F%02d", envelope, frequency) }
}

struct HippelNoteEvent {
    var row: Int
    var channel: Int
    /// Note byte without its legato bit, plus the position's note transpose.
    var note: Int
    /// Bit 7 notes change pitch without restarting either sequence.
    var isLegato: Bool
    var program: HippelProgramKey
    /// Signed per-tick portamento speed of the default COSO player.
    var portamentoSpeed: Int?
    var volumeFade: Int
}

struct HippelSongTimeline {
    struct PositionSpan {
        var position: Int
        var firstRow: Int
        var rowCount: Int
    }

    var speed: Int
    var rowCount: Int
    var events: [HippelNoteEvent]
    var positions: [PositionSpan]
}

/// Replays the default COSO track reader for one pass of a sub-song and
/// records every note on the global row grid.
enum HippelSequencer {
    enum SequencerError: Error, CustomStringConvertible {
        case missingSong(Int)
        case unsupportedPositionCommand(position: Int, command: UInt8)
        case channelsDrift(position: Int)
        case runaway

        var description: String {
            switch self {
                case let .missingSong(index): "sub-song \(index) does not exist"
                case let .unsupportedPositionCommand(position, command): String(format: "position %d uses unsupported command %02X", position, command)
                case let .channelsDrift(position): "channels enter position \(position) on different rows"
                case .runaway: "song does not wrap within 20000 rows"
            }
        }
    }

    private struct Voice {
        var nextPosition: Int
        var track: [UInt8]
        var trackPosition = 0
        var noteTranspose: Int
        var envelopeTranspose: Int
        var rowCounter = 0
        var rowSpeed = 0
        var volumeFade = 100
        var frequency = 0
    }

    static func play(_ module: HippelCOSOModule, song index: Int) throws -> HippelSongTimeline {
        guard module.songs.indices.contains(index) else { throw SequencerError.missingSong(index) }
        let song = module.songs[index]
        var voices = (0..<4).map { channel -> Voice in
            let entry = module.positions[song.startPosition][channel]
            return Voice(nextPosition: song.startPosition + 1, track: module.tracks[entry.track],
                         noteTranspose: entry.noteTranspose, envelopeTranspose: Int(entry.envelopeTransposeByte))
        }
        var events: [HippelNoteEvent] = []
        var entryRows: [[Int: Int]] = Array(repeating: [song.startPosition: 0], count: 4)
        var playOrder = [song.startPosition]
        var wrapped = false
        var row = 0

        while !wrapped {
            guard row < 20_000 else { throw SequencerError.runaway }
            for channel in 0..<4 {
                voices[channel].rowCounter -= 1
                guard voices[channel].rowCounter < 0 else { continue }
                voices[channel].rowCounter = voices[channel].rowSpeed
                readRow: while true {
                    var voice = voices[channel]
                    let byte = voice.trackPosition < voice.track.count ? voice.track[voice.trackPosition] : 0xff
                    switch byte {
                        case 0xff:
                            if voice.nextPosition == song.endPosition {
                                if channel == 0 { wrapped = true }
                                voice.nextPosition = song.startPosition
                            }
                            let entry = module.positions[voice.nextPosition][channel]
                            voice.noteTranspose = entry.noteTranspose
                            let command = entry.envelopeTransposeByte
                            if command > 127 {
                                switch command >> 4 {
                                    case 0xf:
                                        let amount = Int(command & 0x0f)
                                        voice.volumeFade = amount == 0 ? 100 : (15 - amount + 1) * 6
                                    default:
                                        throw SequencerError.unsupportedPositionCommand(position: voice.nextPosition, command: command)
                                }
                            } else {
                                voice.envelopeTranspose = Int(command)
                            }
                            voice.track = module.tracks[entry.track]
                            voice.trackPosition = 0
                            if channel == 0, !wrapped { playOrder.append(voice.nextPosition) }
                            entryRows[channel][voice.nextPosition] = entryRows[channel][voice.nextPosition] ?? row
                            voice.nextPosition += 1
                            voices[channel] = voice
                            continue readRow
                        case 0xfe, 0xfd:
                            voice.rowSpeed = Int(voice.track[voice.trackPosition + 1])
                            voice.rowCounter = voice.rowSpeed
                            voice.trackPosition += 2
                            voices[channel] = voice
                            if byte == 0xfe { continue readRow }
                            break readRow
                        default:
                            let info = voice.track[voice.trackPosition + 1]
                            var argument: UInt8?
                            if info & 0xe0 != 0 {
                                argument = voice.track[voice.trackPosition + 2]
                                voice.trackPosition += 3
                            } else {
                                voice.trackPosition += 2
                            }
                            var envelope = (Int(info & 0x1f) + voice.envelopeTranspose) & 0xff
                            if envelope >= module.envelopes.count { envelope = 0 }
                            let isLegato = byte >= 0x80
                            if !isLegato {
                                let frequency = module.envelopes[envelope].frequencyNumber
                                if frequency != 0x80 {
                                    voice.frequency = info & 0x40 != 0 ? Int(argument ?? 0) : frequency
                                }
                            }
                            events.append(HippelNoteEvent(
                                row: row,
                                channel: channel,
                                note: Int(byte & 0x7f) + voice.noteTranspose,
                                isLegato: isLegato,
                                program: HippelProgramKey(envelope: envelope, frequency: voice.frequency),
                                portamentoSpeed: info & 0x20 != 0 ? Int(Int8(bitPattern: argument ?? 0)) : nil,
                                volumeFade: voice.volumeFade
                            ))
                            voices[channel] = voice
                            break readRow
                    }
                }
            }
            row += 1
        }

        // The wrapping read happened on the last row, which already belongs
        // to the next pass.
        let rowCount = row - 1
        events.removeAll { $0.row >= rowCount }
        var spans: [HippelSongTimeline.PositionSpan] = []
        for (index, position) in playOrder.enumerated() {
            let first = entryRows[0][position] ?? 0
            guard (1..<4).allSatisfy({ entryRows[$0][position] == first }) else {
                throw SequencerError.channelsDrift(position: position)
            }
            let next = index + 1 < playOrder.count ? (entryRows[0][playOrder[index + 1]] ?? rowCount) : rowCount
            spans.append(.init(position: position, firstRow: first, rowCount: next - first))
        }
        return HippelSongTimeline(speed: song.speed, rowCount: rowCount, events: events, positions: spans)
    }
}
