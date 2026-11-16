import CLibXMP
import Foundation
import PaulincheCore

public enum LibXMPMODImporter {
    public enum ImportError: Error, Equatable {
        case couldNotCreateContext
        case unsupportedModule
        case unsupportedChannelCount(Int)
        case missingModuleInfo
        case unsupportedRawMOD
    }

    private static let supportedMODSignatures: Set<String> = ["M.K.", "M!K!", "4CHN", "FLT4"]
    private static let modHeaderSize = 1_084
    private static let amigaPALClock = 7_093_789.2

    public static func importSong(from url: URL) throws -> PaulincheSong {
        try importSong(from: Data(contentsOf: url), fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    public static func importSong(from data: Data, fallbackTitle: String = "Imported MOD") throws -> PaulincheSong {
        let rawMOD = try rawMODStructure(from: data)
        guard let context = xmp_create_context() else {
            throw ImportError.couldNotCreateContext
        }
        defer {
            xmp_release_module(context)
            xmp_free_context(context)
        }

        let loadResult = data.withUnsafeBytes { rawBuffer -> Int32 in
            guard let baseAddress = rawBuffer.baseAddress else { return Int32(XMP_ERROR_LOAD) }
            return xmp_load_module_from_memory(context, baseAddress, CLong(data.count))
        }
        guard loadResult == 0 else {
            throw ImportError.unsupportedModule
        }

        var info = xmp_module_info()
        xmp_get_module_info(context, &info)
        guard let module = info.mod?.pointee else {
            throw ImportError.missingModuleInfo
        }
        guard module.chn == rawMOD.channelCount else {
            throw ImportError.unsupportedChannelCount(Int(module.chn))
        }

        let title = xmpString(module.name).trimmingCharacters(in: .whitespacesAndNewlines)
        let instruments = importedInstruments(from: module)
        let patterns = rawMOD.patterns
        let orders = rawMOD.orders

        return PaulincheSong(
            title: resolvedTitle(embedded: title, fallback: fallbackTitle, generic: "Imported MOD"),
            channelCount: Int(module.chn),
            tempo: Int(module.bpm),
            speed: Int(module.spd),
            playbackMode: .modCompatible,
            orders: orders,
            patterns: patterns,
            instruments: instruments
        )
    }

    public static func importedSampleBank(from song: PaulincheSong) -> SampleBank {
        let samples = song.instruments.enumerated().compactMap { index, instrument -> SampleLibraryEntry? in
            guard case let .sample(sample) = instrument,
                  sample.source?.kind == .importedMOD,
                  !sample.frames.isEmpty
            else { return nil }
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

    public static func amigaPlaybackRate(period: UInt16) -> Double {
        guard period > 0 else { return 0 }
        return amigaPALClock / (2.0 * Double(period))
    }

    private static func importedInstruments(from module: xmp_module) -> [Instrument] {
        guard let xxi = module.xxi else { return [] }
        return (0..<Int(module.ins)).map { index in
            let instrument = xxi[index]
            let name = xmpString(instrument.name).trimmingCharacters(in: .whitespacesAndNewlines)
            guard instrument.nsm > 0,
                  let subinstruments = instrument.sub
            else {
                return .sample(emptySample(slot: index, name: name))
            }

            let subinstrument = subinstruments[0]
            let sampleID = Int(subinstrument.sid)
            guard sampleID >= 0,
                  sampleID < Int(module.smp),
                  let xxs = module.xxs
            else {
                return .sample(emptySample(slot: index, name: name))
            }

            let sample = xxs[sampleID]
            let frames = frames(from: sample)
            let sampleName = xmpString(sample.name).trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = name.isEmpty ? (sampleName.isEmpty ? "MOD Sample \(index + 1)" : sampleName) : name
            return .sample(SampleInstrument(
                name: displayName,
                metadata: SampleMetadata(frameCount: frames.count, sampleRate: amigaPlaybackRate(period: 214), channelCount: 1),
                frames: frames,
                source: SampleSource(
                    kind: .importedMOD,
                    bankID: BuiltInSampleBanks.importedMODBankID,
                    sourceID: "\(index + 1)",
                    detail: displayName
                ),
                defaultVolume: UInt8(min(64, max(0, subinstrument.vol))),
                finetune: Int(subinstrument.fin),
                loop: loop(from: sample, frameCount: frames.count)
            ))
        }
    }

    private static func emptySample(slot: Int, name: String) -> SampleInstrument {
        SampleInstrument(
            name: name.isEmpty ? "MOD Sample \(slot + 1)" : name,
            metadata: SampleMetadata(frameCount: 0, sampleRate: amigaPlaybackRate(period: 214), channelCount: 1),
            frames: [],
            source: nil
        )
    }

    private static func frames(from sample: xmp_sample) -> [Float] {
        guard sample.len > 0, let data = sample.data else { return [] }
        if sample.flg & XMP_SAMPLE_16BIT != 0 {
            let pointer = UnsafeRawPointer(data).assumingMemoryBound(to: Int16.self)
            return (0..<Int(sample.len)).map { Float(pointer[$0]) / 32_768.0 }
        }

        let pointer = UnsafeRawPointer(data).assumingMemoryBound(to: Int8.self)
        return (0..<Int(sample.len)).map { Float(pointer[$0]) / 128.0 }
    }

    private static func loop(from sample: xmp_sample, frameCount: Int) -> SampleLoop? {
        guard sample.flg & XMP_SAMPLE_LOOP != 0, frameCount > 1 else { return nil }
        let start = min(max(0, Int(sample.lps)), frameCount - 1)
        let end = min(max(start + 1, Int(sample.lpe)), frameCount)
        guard end > start + 1 else { return nil }
        return SampleLoop(startFrame: start, endFrame: end)
    }

    private static func rawMODStructure(from data: Data) throws -> RawMODStructure {
        guard data.count >= modHeaderSize else { throw ImportError.unsupportedRawMOD }
        let signature = ascii(data, offset: 1_080, count: 4)
        guard supportedMODSignatures.contains(signature) else { throw ImportError.unsupportedRawMOD }
        let songLength = max(1, min(128, Int(data[950])))
        let orderBytes = Array(data[952..<1_080])
        let orders = orderBytes.prefix(songLength).map { OrderEntry(patternID: Int($0)) }
        let minimumPatternCount = Int(orderBytes.prefix(songLength).max() ?? 0) + 1
        let patternCount = storedPatternCount(
            in: data,
            headerSize: modHeaderSize,
            sampleDataByteCount: sampleDataByteCount(in: data, sampleCount: 31),
            minimumPatternCount: minimumPatternCount
        )
        let channelCount = 4
        let patternDataSize = patternCount * 64 * channelCount * 4
        guard data.count >= modHeaderSize + patternDataSize else { throw ImportError.unsupportedRawMOD }
        let patterns = (0..<patternCount).map { patternID in
            rawPattern(id: patternID, data: data, offset: modHeaderSize + patternID * 64 * channelCount * 4, channelCount: channelCount)
        }
        return RawMODStructure(orders: orders, patterns: patterns, channelCount: channelCount)
    }

    private static func rawPattern(id: Int, data: Data, offset: Int, channelCount: Int) -> Pattern {
        var pattern = Pattern(id: id, channelCount: channelCount)
        for row in 0..<64 {
            let cells = (0..<channelCount).map { channel in
                rawCell(data: data, offset: offset + row * channelCount * 4 + channel * 4)
            }
            pattern.rows[row] = PatternRow(cells: cells)
        }
        return pattern
    }

    private static func rawCell(data: Data, offset: Int) -> PatternCell {
        let b0 = data[offset]
        let b1 = data[offset + 1]
        let b2 = data[offset + 2]
        let b3 = data[offset + 3]
        let period = (UInt16(b0 & 0x0f) << 8) | UInt16(b1)
        let sampleNumber = Int(b0 & 0xf0) | Int(b2 >> 4)
        let effectCode = b2 & 0x0f
        let effectArgument = b3
        let effect = effectCode != 0 || effectArgument != 0
            ? EffectCommand(code: String(format: "%X", effectCode), argument: effectArgument)
            : nil

        return PatternCell(
            note: noteForAmigaPeriod(period),
            instrument: sampleNumber > 0 ? sampleNumber - 1 : nil,
            effect: effect,
            amigaPeriod: period > 0 ? period : nil
        )
    }

    private static func noteForAmigaPeriod(_ period: UInt16) -> Note? {
        guard period > 0 else { return nil }
        let table = amigaPeriodNoteTable
        return table.min { abs($0.period - Int(period)) < abs($1.period - Int(period)) }?.note
    }

    private static let amigaPeriodNoteTable: [(period: Int, note: Note)] = [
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

    private static func ascii(_ data: Data, offset: Int, count: Int) -> String {
        let bytes = data[offset..<(offset + count)].prefix { $0 != 0 }
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }

    private static func sampleDataByteCount(in data: Data, sampleCount: Int) -> Int {
        (0..<sampleCount).reduce(0) { total, index in
            let offset = 20 + index * 30 + 22
            guard offset + 1 < data.count else { return total }
            let lengthWords = (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
            return total + Int(lengthWords) * 2
        }
    }

    private static func storedPatternCount(
        in data: Data,
        headerSize: Int,
        sampleDataByteCount: Int,
        minimumPatternCount: Int
    ) -> Int {
        let remaining = data.count - headerSize - sampleDataByteCount
        guard remaining >= minimumPatternCount * 1_024, remaining % 1_024 == 0 else {
            return minimumPatternCount
        }
        return max(minimumPatternCount, remaining / 1_024)
    }

    private static func xmpString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { rawBuffer in
            let bytes = rawBuffer.prefix { $0 != 0 }
            return String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
        }
    }
}

private struct RawMODStructure {
    var orders: [OrderEntry]
    var patterns: [Pattern]
    var channelCount: Int
}
