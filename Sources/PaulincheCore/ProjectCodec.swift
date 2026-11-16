import Foundation

public enum PaulincheProjectCodec {
    public static let magic = Data([0x50, 0x41, 0x55, 0x4c, 0x49, 0x4e, 0x43, 0x48])
    public static let version: UInt32 = 0

    public enum CodecError: Error, Equatable {
        case invalidMagic
        case unsupportedVersion(UInt32)
        case truncatedHeader
    }

    public static func encode(_ song: PaulincheSong) throws -> Data {
        var data = Data()
        data.append(magic)
        data.append(littleEndianBytes(version))
        let payload = try JSONEncoder.paulinche.encode(song)
        data.append(littleEndianBytes(UInt32(payload.count)))
        data.append(payload)
        return data
    }

    public static func decode(_ data: Data) throws -> PaulincheSong {
        let headerLength = magic.count + 8
        guard data.count >= headerLength else { throw CodecError.truncatedHeader }
        guard data.prefix(magic.count) == magic else { throw CodecError.invalidMagic }

        let versionStart = magic.count
        let versionValue = readLittleEndianUInt32(data, at: versionStart)
        guard versionValue == version else { throw CodecError.unsupportedVersion(versionValue) }

        let lengthStart = versionStart + 4
        let payloadLength = readLittleEndianUInt32(data, at: lengthStart)
        let payloadStart = lengthStart + 4
        let payloadEnd = payloadStart + Int(payloadLength)
        guard data.count >= payloadEnd else { throw CodecError.truncatedHeader }
        var song = try JSONDecoder().decode(PaulincheSong.self, from: data[payloadStart..<payloadEnd])
        restoreMetadataFreePreciseGlides(in: &song)
        return song
    }

    /// Early native-glide builds displayed a rounded `G01`-style fallback but
    /// could omit the exact fractional rate from a saved project. A generated
    /// chain is self-describing: its first G row carries the target note and
    /// the next note closes the span. Reconstruct that rate once while loading
    /// and rewrite the visible byte to the durable native float encoding.
    private static func restoreMetadataFreePreciseGlides(in song: inout PaulincheSong) {
        let patternStreamOffsets = firstPatternStreamOffsets(in: song)
        for patternIndex in song.patterns.indices {
            let patternID = song.patterns[patternIndex].id
            let streamOffset = patternStreamOffsets[patternID] ?? 0
            for channel in 0..<song.channelCount {
                var previousNotePeriod: UInt16?
                var row = 0
                while row < song.patterns[patternIndex].rows.count {
                    let cell = song.patterns[patternIndex].rows[row].cells[channel]
                    defer {
                        if let note = cell.note {
                            previousNotePeriod = cell.amigaPeriod ?? note.amigaPeriod
                        }
                        row += 1
                    }
                    guard let sourcePeriod = previousNotePeriod,
                          let targetNote = cell.note,
                          let effect = cell.effect,
                          effect.code.uppercased() == EffectCommand.preciseTonePortamentoCode,
                          effect.argument > 0,
                          effect.exactTonePortamentoRate == nil,
                          let destinationRow = nextNoteRow(
                              after: row,
                              channel: channel,
                              in: song.patterns[patternIndex]
                          )
                    else { continue }

                    let glideRows = row..<destinationRow
                    guard glideRows.allSatisfy({ candidate in
                        song.patterns[patternIndex].rows[candidate].cells[channel]
                            .effect?.code.uppercased() == EffectCommand.preciseTonePortamentoCode
                    }) else { continue }

                    let availableTicks = glideRows.reduce(into: 0) { total, candidate in
                        let ticks = PlaybackTiming.effectiveTicksPerRow(
                            baseSpeed: song.speed,
                            groove: song.groove,
                            rowStreamIndex: streamOffset + candidate
                        )
                        total += max(0, ticks - 1)
                    }
                    guard availableTicks > 0 else { continue }

                    let targetPeriod = cell.amigaPeriod ?? targetNote.amigaPeriod
                    let rate = Double(abs(Int(targetPeriod) - Int(sourcePeriod))) / Double(availableTicks)
                    guard rate > 0 else { continue }
                    for candidate in glideRows {
                        guard let current = song.patterns[patternIndex].rows[candidate].cells[channel].effect else {
                            continue
                        }
                        let argument = candidate == row
                            ? EffectCommand.encodedTonePortamentoRateArgument(rate)
                            : UInt8(0)
                        song.patterns[patternIndex].rows[candidate].cells[channel].effect = EffectCommand(
                            code: current.code,
                            argument: argument,
                            exactTonePortamentoRate: rate
                        )
                    }
                    if let destinationEffect = song.patterns[patternIndex].rows[destinationRow].cells[channel].effect,
                       destinationEffect.code.uppercased() == EffectCommand.preciseTonePortamentoCode,
                       destinationEffect.exactTonePortamentoRate == nil
                    {
                        song.patterns[patternIndex].rows[destinationRow].cells[channel].effect = EffectCommand(
                            code: destinationEffect.code,
                            argument: 0,
                            exactTonePortamentoRate: rate
                        )
                    }
                }
            }
        }
    }

    private static func nextNoteRow(after row: Int, channel: Int, in pattern: Pattern) -> Int? {
        guard row + 1 < pattern.rows.count else { return nil }
        return (row + 1..<pattern.rows.count).first { candidate in
            pattern.rows[candidate].cells[channel].note != nil
        }
    }

    private static func firstPatternStreamOffsets(in song: PaulincheSong) -> [Pattern.ID: Int] {
        var offsets: [Pattern.ID: Int] = [:]
        var streamRow = 0
        for order in song.orders {
            guard let pattern = song.patterns.first(where: { $0.id == order.patternID }) else { continue }
            if offsets[pattern.id] == nil {
                offsets[pattern.id] = streamRow
            }
            streamRow += pattern.rows.count * max(1, order.repeatCount)
        }
        return offsets
    }

    private static func littleEndianBytes(_ value: UInt32) -> Data {
        var copy = value.littleEndian
        return Data(bytes: &copy, count: MemoryLayout<UInt32>.size)
    }

    private static func readLittleEndianUInt32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}

private extension JSONEncoder {
    static var paulinche: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
