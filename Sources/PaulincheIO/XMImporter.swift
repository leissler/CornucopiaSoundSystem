import Foundation
import PaulincheCore

public enum XMImporter {
    public enum ImportError: Error, Equatable {
        case fileTooSmall
        case invalidSignature
        case unsupportedPackingType(UInt8)
        case truncatedPatternData
        case truncatedInstrumentData
        case truncatedSampleData
    }

    public static func importSong(from url: URL) throws -> PaulincheSong {
        try importSong(from: Data(contentsOf: url), fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    public static func importSong(from data: Data, fallbackTitle: String = "Imported XM") throws -> PaulincheSong {
        let reader = XMReader(data)
        guard reader.canRead(offset: 0, count: 80),
              reader.string(offset: 0, count: 17) == "Extended Module: ",
              reader.byte(at: 37) == 0x1a
        else { throw ImportError.invalidSignature }

        let title = reader.string(offset: 17, count: 20).trimmingCharacters(in: .whitespacesAndNewlines)
        let headerSize = Int(reader.uint32LE(at: 60))
        guard headerSize >= 20, reader.canRead(offset: 60, count: headerSize) else { throw ImportError.fileTooSmall }

        let songLength = max(1, min(256, Int(reader.uint16LE(at: 64))))
        let channelCount = max(1, min(32, Int(reader.uint16LE(at: 68))))
        let patternCount = Int(reader.uint16LE(at: 70))
        let instrumentCount = Int(reader.uint16LE(at: 72))
        let speed = max(1, Int(reader.uint16LE(at: 76)))
        let tempo = max(32, Int(reader.uint16LE(at: 78)))
        let orderBytes = (0..<songLength).map { Int(reader.byte(at: 80 + $0)) }
        let patternsToKeep = max(patternCount, (orderBytes.max() ?? 0) + 1)

        var offset = 60 + headerSize
        var patterns: [Pattern] = []
        for patternID in 0..<patternCount {
            let parsed = try readPattern(id: patternID, data: data, offset: offset, channelCount: channelCount)
            patterns.append(parsed.pattern)
            offset = parsed.nextOffset
        }
        while patterns.count < patternsToKeep {
            patterns.append(Pattern(id: patterns.count, channelCount: channelCount))
        }

        let instrumentResult = try readInstruments(data: data, offset: offset, count: instrumentCount)
        let remappedPatterns = remapPatternInstruments(patterns, instrumentMap: instrumentResult.instrumentMap)
        let orders = orderBytes.map { OrderEntry(patternID: min(max(0, $0), max(0, remappedPatterns.count - 1))) }

        return PaulincheSong(
            title: resolvedTitle(embedded: title, fallback: fallbackTitle, generic: "Imported XM"),
            channelCount: channelCount,
            tempo: tempo,
            speed: speed,
            orders: orders,
            patterns: remappedPatterns,
            instruments: instrumentResult.instruments
        )
    }

    public static func importedSampleBank(from song: PaulincheSong) -> SampleBank {
        let samples = song.instruments.enumerated().compactMap { index, instrument -> SampleLibraryEntry? in
            guard case let .sample(sample) = instrument, sample.source?.kind == .importedXM else { return nil }
            return SampleLibraryEntry(
                id: sample.source?.sourceID ?? "\(index + 1)",
                name: sample.name,
                relativePath: "imported://xm/\(index + 1)",
                tags: ["imported", "xm"],
                rootNote: Note(.c, octave: 4),
                loop: sample.loop
            )
        }
        return SampleBank(
            id: BuiltInSampleBanks.importedXMBankID,
            name: "Imported From XM",
            category: "Imported",
            samples: samples
        )
    }

    private static func readPattern(id: Int, data: Data, offset: Int, channelCount: Int) throws -> (pattern: Pattern, nextOffset: Int) {
        let reader = XMReader(data)
        guard reader.canRead(offset: offset, count: 9) else { throw ImportError.truncatedPatternData }

        let headerLength = max(9, Int(reader.uint32LE(at: offset)))
        guard reader.canRead(offset: offset, count: headerLength) else { throw ImportError.truncatedPatternData }

        let packingType = reader.byte(at: offset + 4)
        guard packingType == 0 else { throw ImportError.unsupportedPackingType(packingType) }

        let rowCount = max(1, Int(reader.uint16LE(at: offset + 5)))
        let packedSize = Int(reader.uint16LE(at: offset + 7))
        let dataOffset = offset + headerLength
        guard reader.canRead(offset: dataOffset, count: packedSize) else { throw ImportError.truncatedPatternData }

        var pattern = Pattern(id: id, rowCount: rowCount, channelCount: channelCount)
        var currentInstrumentByChannel = Array<Int?>(repeating: nil, count: channelCount)
        var cursor = dataOffset
        let end = dataOffset + packedSize

        for row in 0..<rowCount {
            var cells = Array(repeating: PatternCell(), count: channelCount)
            for channel in 0..<channelCount {
                guard cursor < end else { continue }
                let event = try readPatternEvent(reader: reader, cursor: &cursor, end: end)
                let note = note(fromXMValue: event.note)
                let explicitInstrument = instrument(fromXMValue: event.instrument)
                if let explicitInstrument {
                    currentInstrumentByChannel[channel] = explicitInstrument
                }
                cells[channel] = PatternCell(
                    note: note,
                    instrument: explicitInstrument ?? (note == nil ? nil : currentInstrumentByChannel[channel]),
                    volume: volume(fromXMVolume: event.volume),
                    effect: effect(code: event.effectType, argument: event.effectParameter)
                )
            }
            pattern.rows[row] = PatternRow(cells: cells)
        }

        return (pattern, dataOffset + packedSize)
    }

    private static func readPatternEvent(reader: XMReader, cursor: inout Int, end: Int) throws -> XMPatternEvent {
        guard cursor < end else { throw ImportError.truncatedPatternData }
        let first = reader.byte(at: cursor)
        cursor += 1

        var event = XMPatternEvent()
        if first & 0x80 != 0 {
            if first & 0x01 != 0 { event.note = try readEventByte(reader: reader, cursor: &cursor, end: end) }
            if first & 0x02 != 0 { event.instrument = Int(try readEventByte(reader: reader, cursor: &cursor, end: end)) }
            if first & 0x04 != 0 { event.volume = try readEventByte(reader: reader, cursor: &cursor, end: end) }
            if first & 0x08 != 0 { event.effectType = try readEventByte(reader: reader, cursor: &cursor, end: end) }
            if first & 0x10 != 0 { event.effectParameter = try readEventByte(reader: reader, cursor: &cursor, end: end) }
        } else {
            event.note = first
            event.instrument = Int(try readEventByte(reader: reader, cursor: &cursor, end: end))
            event.volume = try readEventByte(reader: reader, cursor: &cursor, end: end)
            event.effectType = try readEventByte(reader: reader, cursor: &cursor, end: end)
            event.effectParameter = try readEventByte(reader: reader, cursor: &cursor, end: end)
        }
        return event
    }

    private static func readEventByte(reader: XMReader, cursor: inout Int, end: Int) throws -> UInt8 {
        guard cursor < end else { throw ImportError.truncatedPatternData }
        defer { cursor += 1 }
        return reader.byte(at: cursor)
    }

    private static func readInstruments(data: Data, offset: Int, count: Int) throws -> (instruments: [Instrument], instrumentMap: [Int: XMInstrumentImport]) {
        let reader = XMReader(data)
        var offset = offset
        var instruments: [Instrument] = []
        var instrumentMap: [Int: XMInstrumentImport] = [:]

        for instrumentIndex in 0..<count {
            guard reader.canRead(offset: offset, count: 29) else { throw ImportError.truncatedInstrumentData }
            let instrumentStart = offset
            let instrumentSize = Int(reader.uint32LE(at: offset))
            guard instrumentSize >= 29, reader.canRead(offset: offset, count: instrumentSize) else {
                throw ImportError.truncatedInstrumentData
            }

            let instrumentName = reader.string(offset: offset + 4, count: 22).trimmingCharacters(in: .whitespacesAndNewlines)
            let sampleCount = Int(reader.uint16LE(at: offset + 27))
            let sampleMap = readSampleMap(reader: reader, instrumentStart: instrumentStart, instrumentSize: instrumentSize, sampleCount: sampleCount)
            let volumeEnvelope = readVolumeEnvelope(reader: reader, instrumentStart: instrumentStart, instrumentSize: instrumentSize, sampleCount: sampleCount)
            offset += instrumentSize

            guard sampleCount > 0 else { continue }

            var sampleHeaders: [XMSampleHeader] = []
            for _ in 0..<sampleCount {
                guard reader.canRead(offset: offset, count: 40) else { throw ImportError.truncatedInstrumentData }
                sampleHeaders.append(readSampleHeader(reader: reader, offset: offset))
                offset += 40
            }

            var sampleImports: [XMSampleImport] = []
            for (sampleIndex, header) in sampleHeaders.enumerated() {
                guard header.lengthBytes > 0 else {
                    sampleImports.append(XMSampleImport(instrumentIndex: nil, relativeNote: header.relativeNote, finetune: header.finetune))
                    continue
                }
                let sample = try readSample(reader: reader, offset: offset, header: header)
                offset += header.lengthBytes

                let sourceID = "\(instrumentIndex + 1).\(sampleIndex + 1)"
                let name = displayName(instrumentName: instrumentName, sampleName: header.name, instrumentIndex: instrumentIndex, sampleIndex: sampleIndex)
                let instrument = SampleInstrument(
                    name: name,
                    metadata: SampleMetadata(frameCount: sample.frames.count, sampleRate: 8_363, channelCount: 1),
                    frames: sample.frames,
                    source: SampleSource(
                        kind: .importedXM,
                        bankID: BuiltInSampleBanks.importedXMBankID,
                        sourceID: sourceID,
                        detail: header.name
                    ),
                    defaultVolume: header.volume,
                    finetune: header.finetune,
                    loop: sample.loop,
                    volumeEnvelope: volumeEnvelope
                )
                sampleImports.append(XMSampleImport(instrumentIndex: instruments.count, relativeNote: header.relativeNote, finetune: header.finetune))
                instruments.append(.sample(instrument))
            }

            instrumentMap[instrumentIndex] = XMInstrumentImport(sampleMap: sampleMap, samples: sampleImports)
        }

        return (instruments, instrumentMap)
    }

    private static func readSampleMap(reader: XMReader, instrumentStart: Int, instrumentSize: Int, sampleCount: Int) -> [UInt8] {
        guard sampleCount > 0, instrumentSize >= 129, reader.canRead(offset: instrumentStart + 33, count: 96) else {
            return Array(repeating: 0, count: 96)
        }
        return (0..<96).map { reader.byte(at: instrumentStart + 33 + $0) }
    }

    private static func readVolumeEnvelope(reader: XMReader, instrumentStart: Int, instrumentSize: Int, sampleCount: Int) -> SampleVolumeEnvelope? {
        guard sampleCount > 0,
              instrumentSize >= 243,
              reader.canRead(offset: instrumentStart + 129, count: 114)
        else { return nil }

        let envelopeType = reader.byte(at: instrumentStart + 233)
        guard envelopeType & 0x01 != 0 else { return nil }

        let pointCount = min(12, Int(reader.byte(at: instrumentStart + 225)))
        guard pointCount > 0 else { return nil }

        let points = (0..<pointCount).map { index in
            let offset = instrumentStart + 129 + index * 4
            return SampleVolumeEnvelopePoint(
                tick: Int(reader.uint16LE(at: offset)),
                value: min(reader.byte(at: offset + 2), 64)
            )
        }

        let sustainPoint = envelopeType & 0x02 != 0 ? Int(reader.byte(at: instrumentStart + 227)) : nil
        let loop: SampleVolumeEnvelopeLoop?
        if envelopeType & 0x04 != 0 {
            loop = SampleVolumeEnvelopeLoop(
                startPoint: Int(reader.byte(at: instrumentStart + 228)),
                endPoint: Int(reader.byte(at: instrumentStart + 229))
            )
        } else {
            loop = nil
        }

        return SampleVolumeEnvelope(points: points, sustainPoint: sustainPoint, loop: loop)
    }

    private static func readSampleHeader(reader: XMReader, offset: Int) -> XMSampleHeader {
        let flags = reader.byte(at: offset + 14)
        return XMSampleHeader(
            lengthBytes: Int(reader.uint32LE(at: offset)),
            loopStartBytes: Int(reader.uint32LE(at: offset + 4)),
            loopLengthBytes: Int(reader.uint32LE(at: offset + 8)),
            volume: min(reader.byte(at: offset + 12), 64),
            finetune: Int(Int8(bitPattern: reader.byte(at: offset + 13))),
            is16Bit: flags & 0x10 != 0,
            hasLoop: flags & 0x03 != 0,
            relativeNote: Int(Int8(bitPattern: reader.byte(at: offset + 16))),
            name: reader.string(offset: offset + 18, count: 22).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func readSample(reader: XMReader, offset: Int, header: XMSampleHeader) throws -> (frames: [Float], loop: SampleLoop?) {
        guard reader.canRead(offset: offset, count: header.lengthBytes) else { throw ImportError.truncatedSampleData }

        let bytesPerFrame = header.is16Bit ? 2 : 1
        let frameCount = header.lengthBytes / bytesPerFrame
        var frames: [Float] = []
        frames.reserveCapacity(frameCount)

        if header.is16Bit {
            var accumulator = Int16(0)
            for index in 0..<frameCount {
                let delta = Int16(bitPattern: reader.uint16LE(at: offset + index * 2))
                accumulator = accumulator &+ delta
                frames.append(max(-1, min(1, Float(accumulator) / 32_768.0)))
            }
        } else {
            var accumulator = Int8(0)
            for index in 0..<frameCount {
                let delta = Int8(bitPattern: reader.byte(at: offset + index))
                accumulator = accumulator &+ delta
                frames.append(max(-1, min(1, Float(accumulator) / 128.0)))
            }
        }

        let loop = normalizedLoop(header: header, frameCount: frames.count, bytesPerFrame: bytesPerFrame)
        return (frames, loop)
    }

    private static func normalizedLoop(header: XMSampleHeader, frameCount: Int, bytesPerFrame: Int) -> SampleLoop? {
        guard header.hasLoop, frameCount > 1 else { return nil }
        let start = min(max(0, header.loopStartBytes / bytesPerFrame), frameCount - 1)
        let length = max(0, header.loopLengthBytes / bytesPerFrame)
        let end = min(frameCount, start + length)
        guard end > start + 1 else { return nil }
        return SampleLoop(startFrame: start, endFrame: end)
    }

    private static func remapPatternInstruments(_ patterns: [Pattern], instrumentMap: [Int: XMInstrumentImport]) -> [Pattern] {
        patterns.map { pattern in
            var remapped = pattern
            for rowIndex in remapped.rows.indices {
                for cellIndex in remapped.rows[rowIndex].cells.indices {
                    guard let original = remapped.rows[rowIndex].cells[cellIndex].instrument,
                          let instrument = instrumentMap[original]
                    else { continue }

                    let sampleSlot = sampleSlot(for: remapped.rows[rowIndex].cells[cellIndex].note, instrument: instrument)
                    guard instrument.samples.indices.contains(sampleSlot),
                          let mappedInstrument = instrument.samples[sampleSlot].instrumentIndex
                    else {
                        remapped.rows[rowIndex].cells[cellIndex].instrument = nil
                        continue
                    }

                    remapped.rows[rowIndex].cells[cellIndex].instrument = mappedInstrument
                    if let note = remapped.rows[rowIndex].cells[cellIndex].note {
                        let transposed = min(127, max(0, note.midiNote + instrument.samples[sampleSlot].relativeNote))
                        remapped.rows[rowIndex].cells[cellIndex].note = Note(midiNote: transposed)
                    }
                }
            }
            return remapped
        }
    }

    private static func sampleSlot(for note: Note?, instrument: XMInstrumentImport) -> Int {
        guard let note else { return 0 }
        let xmNoteValue = note.midiNote - 11
        guard (1...96).contains(xmNoteValue) else { return 0 }
        return Int(instrument.sampleMap[xmNoteValue - 1])
    }

    private static func note(fromXMValue value: UInt8?) -> Note? {
        guard let value, (1...96).contains(value) else { return nil }
        let semitone = Int(value) - 1
        guard let pitch = PitchClass(rawValue: semitone % 12) else { return nil }
        return Note(pitch, octave: semitone / 12)
    }

    private static func instrument(fromXMValue value: Int?) -> Int? {
        guard let value, value > 0 else { return nil }
        return value - 1
    }

    private static func volume(fromXMVolume value: UInt8?) -> UInt8? {
        guard let value, (0x10...0x50).contains(value) else { return nil }
        return min(64, value - 0x10)
    }

    private static func effect(code: UInt8?, argument: UInt8?) -> EffectCommand? {
        let code = code ?? 0
        let argument = argument ?? 0
        guard code != 0 || argument != 0 else { return nil }
        return EffectCommand(code: String(format: "%X", code), argument: argument)
    }

    private static func displayName(instrumentName: String, sampleName: String, instrumentIndex: Int, sampleIndex: Int) -> String {
        if !sampleName.isEmpty, sampleName != instrumentName {
            return sampleName
        }
        if !instrumentName.isEmpty {
            return sampleIndex == 0 ? instrumentName : "\(instrumentName) \(sampleIndex + 1)"
        }
        return "XM Sample \(instrumentIndex + 1).\(sampleIndex + 1)"
    }
}

private struct XMPatternEvent {
    var note: UInt8?
    var instrument: Int?
    var volume: UInt8?
    var effectType: UInt8?
    var effectParameter: UInt8?
}

private struct XMInstrumentImport {
    var sampleMap: [UInt8]
    var samples: [XMSampleImport]
}

private struct XMSampleImport {
    var instrumentIndex: Int?
    var relativeNote: Int
    var finetune: Int
}

private struct XMSampleHeader {
    var lengthBytes: Int
    var loopStartBytes: Int
    var loopLengthBytes: Int
    var volume: UInt8
    var finetune: Int
    var is16Bit: Bool
    var hasLoop: Bool
    var relativeNote: Int
    var name: String
}

private struct XMReader {
    private let data: Data

    init(_ data: Data) {
        self.data = data
    }

    func canRead(offset: Int, count: Int) -> Bool {
        offset >= 0 && count >= 0 && offset <= data.count && offset + count <= data.count
    }

    func byte(at offset: Int) -> UInt8 {
        data[offset]
    }

    func uint16LE(at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    func uint32LE(at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    func string(offset: Int, count: Int) -> String {
        guard canRead(offset: offset, count: count) else { return "" }
        let bytes = data[offset..<(offset + count)].prefix { $0 != 0 }
        return String(bytes: bytes, encoding: .isoLatin1) ?? String(bytes: bytes, encoding: .ascii) ?? ""
    }
}
