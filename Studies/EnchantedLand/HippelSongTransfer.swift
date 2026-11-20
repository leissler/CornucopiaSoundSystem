import Foundation

/// Turns one pass of a Hippel sub-song into a native four-channel song:
/// one pattern per distinct position, one instrument per sounding program.
struct HippelSongTransfer {
    struct Voicing {
        var name: String
        var color: InstrumentColor
    }

    struct Result {
        var song: PaulincheSong
        var instruments: [HippelTransferredInstrument]
        var rests: [HippelProgramKey]
        var report: [String]
    }

    let module: HippelCOSOModule
    let timeline: HippelSongTimeline
    let voicing: (HippelProgramKey) -> Voicing

    func run(title: String, ids: inout DeterministicIDs) throws -> Result {
        let usage = programUsage()
        var transferred: [HippelTransferredInstrument] = []
        var rests: [HippelProgramKey] = []
        var report: [String] = []
        for program in usage.keys.sorted() {
            let voice = voicing(program)
            do {
                let instruments = try HippelInstrumentTransfer.transfer(
                    module: module, program: program, usage: usage[program]!,
                    name: voice.name, color: voice.color, ids: &ids)
                transferred += instruments
                for instrument in instruments {
                    report.append("\(program) -> \(instrument.instrument.name): \(instrument.report)")
                }
            } catch HippelInstrumentTransfer.TransferError.silentProgram {
                rests.append(program)
                report.append("\(program) -> note cut (the program is silent)")
            }
        }

        var patterns: [Pattern] = []
        var orders: [OrderEntry] = []
        var activeInstrument: [HippelTransferredInstrument?] = Array(repeating: nil, count: 4)
        var trackerVolume: [UInt8?] = Array(repeating: nil, count: 4)
        let eventsByRow = Dictionary(grouping: timeline.events, by: \.row)
        let speed = timeline.speed

        for span in timeline.positions {
            guard span.rowCount % PaulincheConstants.patternRowStep == 0,
                  span.rowCount <= PaulincheConstants.maxPatternRows
            else { throw TransferError.irregularPositionLength(position: span.position, rows: span.rowCount) }
            var pattern = Pattern(id: patterns.count, name: String(format: "Position %02d", span.position), rowCount: span.rowCount)
            var portamento: [EffectCommand?] = Array(repeating: nil, count: 4)
            for localRow in 0..<span.rowCount {
                let row = span.firstRow + localRow
                for channel in 0..<4 {
                    var cell = PatternCell()
                    if let event = eventsByRow[row]?.first(where: { $0.channel == channel }) {
                        let volume = event.volumeFade < 100 ? UInt8((64 * event.volumeFade + 50) / 100) : nil
                        portamento[channel] = nil
                        if event.isLegato {
                            if let active = activeInstrument[channel], case let .relative(offset) = active.pitch {
                                cell = PatternCell(note: Note(midiNote: event.note + offset), volume: volume, effect: .legato())
                            }
                        } else if rests.contains(event.program) {
                            activeInstrument[channel] = nil
                            cell = PatternCell(effect: .noteCut())
                        } else if let instrument = instrument(for: event, in: transferred) {
                            activeInstrument[channel] = instrument
                            let note: Int = switch instrument.pitch {
                                case let .relative(offset): event.note + offset
                                case let .fixed(note): note
                            }
                            if let speed = event.portamentoSpeed, case .relative = instrument.pitch,
                               let period = Note(midiNote: note)?.amigaPeriod {
                                let amount = UInt8(min(255, max(1, (abs(speed) * Int(period) + 512) / 1024)))
                                portamento[channel] = EffectCommand(code: speed >= 0 ? "1" : "2", argument: amount)
                            }
                            cell = PatternCell(note: Note(midiNote: note),
                                               instrument: transferred.firstIndex { $0.instrument.id == instrument.instrument.id },
                                               volume: volume, effect: portamento[channel])
                        }
                        if cell.note != nil || cell.effect != nil { trackerVolume[channel] = volume }
                    } else if let slide = portamento[channel] {
                        cell.effect = slide
                    }
                    // The Hippel fade acts on held notes at once; a bare
                    // volume cell does the same for a sustained voice.
                    if localRow == 0, cell.note == nil, activeInstrument[channel] != nil,
                       let fade = eventsFade(channel: channel, atOrBefore: row), fade != trackerVolume[channel] ?? 64 {
                        cell.volume = fade
                        trackerVolume[channel] = fade
                    }
                    pattern.rows[localRow].cells[channel] = cell
                }
            }
            if let existing = patterns.first(where: { $0.rows == pattern.rows }) {
                orders.append(OrderEntry(patternID: existing.id))
            } else {
                orders.append(OrderEntry(patternID: pattern.id))
                patterns.append(pattern)
            }
        }

        report.insert("\(timeline.positions.count) positions -> \(patterns.count) distinct patterns, "
            + "\(timeline.rowCount) rows at speed \(speed) = \(timeline.rowCount * speed) PAL ticks "
            + String(format: "(%.1f s)", Double(timeline.rowCount * speed) / 50), at: 0)
        let song = PaulincheSong(title: title, channelCount: 4, tempo: 125, speed: speed,
                                 orders: orders, patterns: patterns, instruments: transferred.map(\.instrument))
        return Result(song: song, instruments: transferred, rests: rests, report: report)
    }

    enum TransferError: Error, CustomStringConvertible {
        case irregularPositionLength(position: Int, rows: Int)

        var description: String {
            switch self {
                case let .irregularPositionLength(position, rows): "position \(position) lasts \(rows) rows, not whole bars"
            }
        }
    }

    private func instrument(for event: HippelNoteEvent, in instruments: [HippelTransferredInstrument]) -> HippelTransferredInstrument? {
        instruments.first { $0.program == event.program && $0.triggerNote == event.note }
            ?? instruments.first { $0.program == event.program && $0.triggerNote == nil }
    }

    /// The fade in force on a channel at a row: the latest event's, which is
    /// what the Hippel voice multiplies its volume by.
    private func eventsFade(channel: Int, atOrBefore row: Int) -> UInt8? {
        let entering = timeline.events.first { $0.channel == channel && $0.row >= row }
        guard let fade = entering?.volumeFade else { return nil }
        return UInt8((64 * fade + 50) / 100)
    }

    private func programUsage() -> [HippelProgramKey: HippelProgramUsage] {
        var usage: [HippelProgramKey: HippelProgramUsage] = [:]
        let songTicks = timeline.rowCount * timeline.speed
        for channel in 0..<4 {
            let triggers = timeline.events.filter { $0.channel == channel && !$0.isLegato }
            for (index, trigger) in triggers.enumerated() {
                let end = index + 1 < triggers.count ? triggers[index + 1].row * timeline.speed : songTicks
                usage[trigger.program, default: .init()].triggerCounts[trigger.note, default: 0] += 1
                usage[trigger.program]!.longestTicks = max(usage[trigger.program]!.longestTicks,
                                                          min(1024, end - trigger.row * timeline.speed))
            }
        }
        return usage
    }
}
