import Foundation
import PaulincheCore

public enum MODImporter {
    public enum ImportError: Error, Equatable {
        case fileTooSmall
        case unsupportedSignature(String)
        case truncatedSampleData
    }

    public static let supportedSignatures: Set<String> = ["M.K.", "M!K!", "4CHN", "FLT4"]

    public static func importSong(from url: URL) throws -> PaulincheSong {
        let data = try Data(contentsOf: url)
        return try importSong(from: data, fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    public static func importSong(from data: Data, fallbackTitle: String = "Imported MOD") throws -> PaulincheSong {
        if let song = try? LibXMPMODImporter.importSong(from: data, fallbackTitle: fallbackTitle) {
            return song
        }
        return try importSongNatively(from: data, fallbackTitle: fallbackTitle)
    }

    private static func importSongNatively(from data: Data, fallbackTitle: String) throws -> PaulincheSong {
        let format = try detectFormat(data)

        let title = ascii(data, offset: 0, count: 20).trimmingCharacters(in: .whitespacesAndNewlines)
        let sampleHeaders = (0..<format.sampleCount).map { readSampleHeader(index: $0, data: data) }
        let songLength = max(1, min(128, Int(data[format.songLengthOffset])))
        let orderBytes = Array(data[format.orderTableOffset..<(format.orderTableOffset + 128)])
        let orders = orderBytes.prefix(songLength).map { OrderEntry(patternID: Int($0)) }
        let highestPattern = Int(orderBytes.prefix(songLength).max() ?? 0)
        let patternCount = storedPatternCount(
            in: data,
            format: format,
            sampleHeaders: sampleHeaders,
            minimumPatternCount: highestPattern + 1
        )
        let patternsOffset = format.patternsOffset
        let sampleDataOffset = patternsOffset + patternCount * 1024
        guard data.count >= sampleDataOffset else { throw ImportError.fileTooSmall }

        var song = PaulincheSong(
            title: resolvedTitle(embedded: title, fallback: fallbackTitle, generic: "Imported MOD"),
            playbackMode: .modCompatible,
            orders: orders,
            patterns: (0..<patternCount).map { Pattern(id: $0) },
            instruments: []
        )

        for patternIndex in 0..<patternCount {
            song.patterns[patternIndex] = readPattern(id: patternIndex, data: data, offset: patternsOffset + patternIndex * 1024)
        }

        var sampleOffset = sampleDataOffset
        for (index, header) in sampleHeaders.enumerated() {
            guard header.lengthBytes > 0 else { continue }
            let end = sampleOffset + header.lengthBytes
            guard end <= data.count else { throw ImportError.truncatedSampleData }
            let frames = data[sampleOffset..<end].map { byte -> Float in
                Float(Int8(bitPattern: byte)) / 128.0
            }
            sampleOffset = end

            let loop = normalizedLoop(header: header, frameCount: frames.count)
            let instrument = SampleInstrument(
                name: header.name.isEmpty ? "MOD Sample \(index + 1)" : header.name,
                metadata: SampleMetadata(frameCount: frames.count, sampleRate: 16_574, channelCount: 1),
                frames: frames,
                source: SampleSource(
                    kind: .importedMOD,
                    bankID: BuiltInSampleBanks.importedMODBankID,
                    sourceID: "\(index + 1)",
                    detail: header.name
                ),
                defaultVolume: header.volume,
                finetune: header.finetune * 16,
                loop: loop
            )
            song.instruments.append(.sample(instrument))
        }

        return song
    }

    private static func normalizedLoop(header: MODSampleHeader, frameCount: Int) -> SampleLoop? {
        guard header.loopLengthBytes > 2, frameCount > 1 else { return nil }
        let start = min(max(0, header.loopStartBytes), frameCount - 1)
        let end = min(max(start, header.loopStartBytes + header.loopLengthBytes), frameCount)
        guard end > start + 1 else { return nil }
        return SampleLoop(startFrame: start, endFrame: end)
    }

    public static func importedSampleBank(from song: PaulincheSong) -> SampleBank {
        if song.instruments.contains(where: { instrument in
            guard case let .sample(sample) = instrument else { return false }
            return sample.source?.kind == .importedMOD && sample.frames.isEmpty
        }) {
            return LibXMPMODImporter.importedSampleBank(from: song)
        }

        let samples = song.instruments.enumerated().compactMap { index, instrument -> SampleLibraryEntry? in
            guard case let .sample(sample) = instrument, sample.source?.kind == .importedMOD else { return nil }
            return SampleLibraryEntry(
                id: sample.source?.sourceID ?? "\(index + 1)",
                name: sample.name,
                relativePath: "imported://mod/\(index + 1)",
                tags: ["imported", "mod"],
                rootNote: Note(.c, octave: 4),
                loop: sample.loop
            )
        }
        return SampleBank(
            id: BuiltInSampleBanks.importedMODBankID,
            name: "Imported From MOD",
            category: "Imported",
            samples: samples
        )
    }

    private static func readPattern(id: Int, data: Data, offset: Int) -> Pattern {
        var pattern = Pattern(id: id)
        for row in 0..<64 {
            var cells: [PatternCell] = []
            for channel in 0..<4 {
                let cellOffset = offset + row * 16 + channel * 4
                cells.append(readCell(data: data, offset: cellOffset))
            }
            pattern.rows[row] = PatternRow(cells: cells)
        }
        return pattern
    }

    private static func detectFormat(_ data: Data) throws -> MODFormat {
        if data.count >= 1084 {
            let signature = ascii(data, offset: 1080, count: 4)
            if supportedSignatures.contains(signature) {
                return MODFormat(sampleCount: 31, songLengthOffset: 950, orderTableOffset: 952, patternsOffset: 1084)
            }
            if let legacy = legacyFormatIfValid(data) {
                return legacy
            }
            throw ImportError.unsupportedSignature(signature)
        }

        if let legacy = legacyFormatIfValid(data) {
            return legacy
        }

        throw ImportError.fileTooSmall
    }

    private static func legacyFormatIfValid(_ data: Data) -> MODFormat? {
        let format = MODFormat(sampleCount: 15, songLengthOffset: 470, orderTableOffset: 472, patternsOffset: 600)
        guard data.count >= format.patternsOffset else { return nil }
        let songLength = Int(data[format.songLengthOffset])
        guard (1...128).contains(songLength) else { return nil }

        let orderBytes = Array(data[format.orderTableOffset..<(format.orderTableOffset + 128)])
        let highestPattern = Int(orderBytes.prefix(songLength).max() ?? 0)
        guard highestPattern < 128 else { return nil }

        let sampleHeaders = (0..<format.sampleCount).map { readSampleHeader(index: $0, data: data) }
        let sampleDataOffset = format.patternsOffset + (highestPattern + 1) * 1024
        let expectedMinimumSize = sampleDataOffset + sampleHeaders.reduce(0) { $0 + $1.lengthBytes }
        guard data.count >= expectedMinimumSize else { return nil }

        return format
    }

    private static func storedPatternCount(
        in data: Data,
        format: MODFormat,
        sampleHeaders: [MODSampleHeader],
        minimumPatternCount: Int
    ) -> Int {
        let sampleDataByteCount = sampleHeaders.reduce(0) { $0 + $1.lengthBytes }
        let remaining = data.count - format.patternsOffset - sampleDataByteCount
        guard remaining >= minimumPatternCount * 1_024, remaining % 1_024 == 0 else {
            return minimumPatternCount
        }
        return max(minimumPatternCount, remaining / 1_024)
    }

    private static func readCell(data: Data, offset: Int) -> PatternCell {
        let b0 = data[offset]
        let b1 = data[offset + 1]
        let b2 = data[offset + 2]
        let b3 = data[offset + 3]
        let period = (UInt16(b0 & 0x0f) << 8) | UInt16(b1)
        let sampleNumber = Int(b0 & 0xf0) | Int(b2 >> 4)
        let effectCode = b2 & 0x0f
        let effectArgument = b3

        let note = noteForAmigaPeriod(period)
        let instrument = sampleNumber > 0 ? sampleNumber - 1 : nil
        let effect = effectCode != 0 || effectArgument != 0
            ? EffectCommand(code: String(format: "%X", effectCode), argument: effectArgument)
            : nil
        return PatternCell(note: note, instrument: instrument, effect: effect, amigaPeriod: period > 0 ? period : nil)
    }

    private static func readSampleHeader(index: Int, data: Data) -> MODSampleHeader {
        let offset = 20 + index * 30
        let name = ascii(data, offset: offset, count: 22).trimmingCharacters(in: .whitespacesAndNewlines)
        let lengthWords = readBigEndianUInt16(data, offset: offset + 22)
        let finetuneNibble = data[offset + 24] & 0x0f
        let finetune = finetuneNibble < 8 ? Int(finetuneNibble) : Int(finetuneNibble) - 16
        let volume = min(data[offset + 25], 64)
        let loopStartWords = readBigEndianUInt16(data, offset: offset + 26)
        let loopLengthWords = readBigEndianUInt16(data, offset: offset + 28)
        return MODSampleHeader(
            name: name,
            lengthBytes: Int(lengthWords) * 2,
            finetune: finetune,
            volume: volume,
            loopStartBytes: Int(loopStartWords) * 2,
            loopLengthBytes: Int(loopLengthWords) * 2
        )
    }

    private static func ascii(_ data: Data, offset: Int, count: Int) -> String {
        let bytes = data[offset..<(offset + count)].prefix { $0 != 0 }
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }

    private static func readBigEndianUInt16(_ data: Data, offset: Int) -> UInt16 {
        (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private static func noteForAmigaPeriod(_ period: UInt16) -> Note? {
        guard period > 0 else { return nil }
        let table: [(Int, Note)] = [
            (1712, Note(.c, octave: 1)), (1616, Note(.cSharp, octave: 1)), (1524, Note(.d, octave: 1)),
            (1440, Note(.dSharp, octave: 1)), (1356, Note(.e, octave: 1)), (1280, Note(.f, octave: 1)),
            (1208, Note(.fSharp, octave: 1)), (1140, Note(.g, octave: 1)), (1076, Note(.gSharp, octave: 1)),
            (1016, Note(.a, octave: 1)), (960, Note(.aSharp, octave: 1)), (906, Note(.b, octave: 1)),
            (856, Note(.c, octave: 2)), (808, Note(.cSharp, octave: 2)), (762, Note(.d, octave: 2)),
            (720, Note(.dSharp, octave: 2)), (678, Note(.e, octave: 2)), (640, Note(.f, octave: 2)),
            (604, Note(.fSharp, octave: 2)), (570, Note(.g, octave: 2)), (538, Note(.gSharp, octave: 2)),
            (508, Note(.a, octave: 2)), (480, Note(.aSharp, octave: 2)), (453, Note(.b, octave: 2)),
            (428, Note(.c, octave: 3)), (404, Note(.cSharp, octave: 3)), (381, Note(.d, octave: 3)),
            (360, Note(.dSharp, octave: 3)), (339, Note(.e, octave: 3)), (320, Note(.f, octave: 3)),
            (302, Note(.fSharp, octave: 3)), (285, Note(.g, octave: 3)), (269, Note(.gSharp, octave: 3)),
            (254, Note(.a, octave: 3)), (240, Note(.aSharp, octave: 3)), (226, Note(.b, octave: 3)),
            (214, Note(.c, octave: 4)), (202, Note(.cSharp, octave: 4)), (190, Note(.d, octave: 4)),
            (180, Note(.dSharp, octave: 4)), (170, Note(.e, octave: 4)), (160, Note(.f, octave: 4)),
            (151, Note(.fSharp, octave: 4)), (143, Note(.g, octave: 4)), (135, Note(.gSharp, octave: 4)),
            (127, Note(.a, octave: 4)), (120, Note(.aSharp, octave: 4)), (113, Note(.b, octave: 4)),
        ]
        return table.min { abs($0.0 - Int(period)) < abs($1.0 - Int(period)) }?.1
    }
}

private struct MODFormat {
    var sampleCount: Int
    var songLengthOffset: Int
    var orderTableOffset: Int
    var patternsOffset: Int
}

private struct MODSampleHeader {
    var name: String
    var lengthBytes: Int
    var finetune: Int
    var volume: UInt8
    var loopStartBytes: Int
    var loopLengthBytes: Int
}
