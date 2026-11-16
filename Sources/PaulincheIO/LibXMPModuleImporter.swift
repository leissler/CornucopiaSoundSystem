import CLibXMP
import Foundation
import PaulincheCore

public enum LibXMPModuleImporter {
    public enum ImportError: Error, Equatable {
        case couldNotCreateContext
        case unsupportedModule
        case missingModuleInfo
        case missingPattern(Int)
        case missingTrack(pattern: Int, channel: Int)
    }

    public static func importSong(from url: URL) throws -> PaulincheSong {
        try importSong(
            from: Data(contentsOf: url),
            sourceFormat: url.pathExtension.uppercased(),
            fallbackTitle: url.deletingPathExtension().lastPathComponent
        )
    }

    public static func importSong(from data: Data, sourceFormat: String = "Module", fallbackTitle: String = "") throws -> PaulincheSong {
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
        guard let modulePointer = info.mod else {
            throw ImportError.missingModuleInfo
        }
        let module = modulePointer.pointee
        let title = xmpString(module.name).trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceName = sourceFormat.isEmpty ? "Module" : sourceFormat.uppercased()

        return PaulincheSong(
            title: resolvedTitle(embedded: title, fallback: fallbackTitle, generic: "Imported \(sourceName)"),
            channelCount: Int(module.chn),
            tempo: Int(module.bpm),
            speed: Int(module.spd),
            playbackMode: sourceName == "MOD" ? .modCompatible : .paulincheNative,
            orders: orders(from: module),
            patterns: try patterns(from: modulePointer),
            instruments: instruments(from: module, sourceFormat: sourceName)
        )
    }

    public static func importedSampleBank(from song: PaulincheSong) -> SampleBank {
        let samples = song.instruments.enumerated().compactMap { index, instrument -> SampleLibraryEntry? in
            guard case let .sample(sample) = instrument,
                  sample.source?.kind == .importedModule,
                  !sample.frames.isEmpty
            else { return nil }
            return SampleLibraryEntry(
                id: sample.source?.sourceID ?? "\(index + 1)",
                name: sample.name,
                relativePath: "imported://module/\(index + 1)",
                tags: ["imported", "module"],
                rootNote: Note(.c, octave: 4),
                loop: sample.loop
            )
        }
        return SampleBank(
            id: BuiltInSampleBanks.importedModuleBankID,
            name: "Imported From Module",
            category: "Imported",
            samples: samples
        )
    }

    private static func orders(from module: xmp_module) -> [OrderEntry] {
        let length = max(0, min(Int(module.len), Int(XMP_MAX_MOD_LENGTH)))
        let entries = withUnsafeBytes(of: module.xxo) { rawBuffer -> [OrderEntry] in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            return (0..<length).compactMap { index in
                let marker = bytes[index]
                if marker == UInt8(XMP_MARK_END) {
                    return nil
                }
                if marker == UInt8(XMP_MARK_SKIP) {
                    return nil
                }
                let patternID = Int(marker)
                guard patternID >= 0, patternID < Int(module.pat) else { return nil }
                return OrderEntry(patternID: patternID)
            }
        }
        return entries.isEmpty ? [OrderEntry(patternID: 0)] : entries
    }

    private static func patterns(from modulePointer: UnsafeMutablePointer<xmp_module>) throws -> [Pattern] {
        let module = modulePointer.pointee
        guard let patternPointers = module.xxp else { return [] }
        guard let trackPointers = module.xxt else { return [] }
        let channelCount = Int(module.chn)

        return try (0..<Int(module.pat)).map { patternID in
            guard let patternPointer = patternPointers[patternID] else {
                throw ImportError.missingPattern(patternID)
            }
            let patternInfo = patternPointer.pointee
            let rowCount = max(1, Int(patternInfo.rows))
            var pattern = Pattern(id: patternID, rowCount: rowCount, channelCount: channelCount)

            for row in 0..<rowCount {
                var cells = Array(repeating: PatternCell(), count: channelCount)
                for channel in 0..<channelCount {
                    let trackID = trackIndex(patternPointer: patternPointer, channel: channel, channelCount: channelCount)
                    guard trackID >= 0, trackID < Int(module.trk), let trackPointer = trackPointers[trackID] else {
                        throw ImportError.missingTrack(pattern: patternID, channel: channel)
                    }
                    let event = event(trackPointer: trackPointer, row: row, rowCount: rowCount)
                    cells[channel] = cell(from: event)
                }
                pattern.rows[row] = PatternRow(cells: cells)
            }
            return pattern
        }
    }

    private static func trackIndex(
        patternPointer: UnsafeMutablePointer<xmp_pattern>,
        channel: Int,
        channelCount: Int
    ) -> Int {
        let indices = UnsafeRawPointer(patternPointer)
            .advanced(by: MemoryLayout<CInt>.stride)
            .assumingMemoryBound(to: CInt.self)
        return Int(indices[channel])
    }

    private static func event(
        trackPointer: UnsafeMutablePointer<xmp_track>,
        row: Int,
        rowCount: Int
    ) -> xmp_event {
        let events = UnsafeRawPointer(trackPointer)
            .advanced(by: MemoryLayout<CInt>.stride)
            .assumingMemoryBound(to: xmp_event.self)
        return events[row]
    }

    private static func cell(from event: xmp_event) -> PatternCell {
        let primaryEffect = effect(code: event.fxt, argument: event.fxp)
        let secondaryEffect = effect(code: event.f2t, argument: event.f2p)
        return PatternCell(
            note: note(fromXMPValue: event.note),
            instrument: instrument(fromXMPValue: event.ins),
            volume: volume(fromXMPValue: event.vol),
            effect: primaryEffect ?? secondaryEffect
        )
    }

    private static func instruments(from module: xmp_module, sourceFormat: String) -> [Instrument] {
        guard let xxi = module.xxi else { return [] }
        return (0..<Int(module.ins)).map { index in
            let instrument = xxi[index]
            let name = xmpString(instrument.name).trimmingCharacters(in: .whitespacesAndNewlines)
            guard instrument.nsm > 0,
                  let subinstruments = instrument.sub
            else {
                return .sample(emptySample(slot: index, name: name, sourceFormat: sourceFormat))
            }

            let subinstrument = subinstruments[0]
            let sampleID = Int(subinstrument.sid)
            guard sampleID >= 0,
                  sampleID < Int(module.smp),
                  let xxs = module.xxs
            else {
                return .sample(emptySample(slot: index, name: name, sourceFormat: sourceFormat))
            }

            let sample = xxs[sampleID]
            let frames = frames(from: sample)
            let sampleName = xmpString(sample.name).trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = name.isEmpty ? (sampleName.isEmpty ? "\(sourceFormat) Sample \(index + 1)" : sampleName) : name
            return .sample(SampleInstrument(
                name: displayName,
                metadata: SampleMetadata(frameCount: frames.count, sampleRate: 8_363, channelCount: 1),
                frames: frames,
                source: SampleSource(
                    kind: .importedModule,
                    bankID: BuiltInSampleBanks.importedModuleBankID,
                    sourceID: "\(index + 1)",
                    detail: displayName
                ),
                defaultVolume: UInt8(min(64, max(0, subinstrument.vol))),
                finetune: Int(subinstrument.fin),
                loop: loop(from: sample, frameCount: frames.count)
            ))
        }
    }

    private static func emptySample(slot: Int, name: String, sourceFormat: String) -> SampleInstrument {
        SampleInstrument(
            name: name.isEmpty ? "\(sourceFormat) Sample \(slot + 1)" : name,
            metadata: SampleMetadata(frameCount: 0, sampleRate: 8_363, channelCount: 1),
            frames: [],
            source: nil
        )
    }

    private static func frames(from sample: xmp_sample) -> [Float] {
        guard sample.len > 0, let data = sample.data else { return [] }
        let is16Bit = sample.flg & XMP_SAMPLE_16BIT != 0
        let isStereo = sample.flg & XMP_SAMPLE_STEREO != 0
        let frameCount = Int(sample.len)

        if is16Bit {
            let pointer = UnsafeRawPointer(data).assumingMemoryBound(to: Int16.self)
            if isStereo {
                return (0..<frameCount).map { index in
                    let left = Float(pointer[index * 2]) / 32_768.0
                    let right = Float(pointer[index * 2 + 1]) / 32_768.0
                    return (left + right) * 0.5
                }
            }
            return (0..<frameCount).map { Float(pointer[$0]) / 32_768.0 }
        }

        let pointer = UnsafeRawPointer(data).assumingMemoryBound(to: Int8.self)
        if isStereo {
            return (0..<frameCount).map { index in
                let left = Float(pointer[index * 2]) / 128.0
                let right = Float(pointer[index * 2 + 1]) / 128.0
                return (left + right) * 0.5
            }
        }
        return (0..<frameCount).map { Float(pointer[$0]) / 128.0 }
    }

    private static func loop(from sample: xmp_sample, frameCount: Int) -> SampleLoop? {
        guard sample.flg & XMP_SAMPLE_LOOP != 0, frameCount > 1 else { return nil }
        let start = min(max(0, Int(sample.lps)), frameCount - 1)
        let end = min(max(start + 1, Int(sample.lpe)), frameCount)
        guard end > start + 1 else { return nil }
        return SampleLoop(startFrame: start, endFrame: end)
    }

    private static func note(fromXMPValue value: UInt8) -> Note? {
        guard value > 0,
              value != UInt8(XMP_KEY_OFF),
              value != UInt8(XMP_KEY_CUT),
              value != UInt8(XMP_KEY_FADE)
        else { return nil }
        let semitone = Int(value) - 25
        guard semitone >= 0, let pitch = PitchClass(rawValue: semitone % 12) else { return nil }
        return Note(pitch, octave: semitone / 12)
    }

    private static func instrument(fromXMPValue value: UInt8) -> Int? {
        guard value > 0 else { return nil }
        return Int(value) - 1
    }

    private static func volume(fromXMPValue value: UInt8) -> UInt8? {
        guard (1...64).contains(value) else { return nil }
        return value
    }

    private static func effect(code: UInt8, argument: UInt8) -> EffectCommand? {
        guard code != 0 || argument != 0 else { return nil }
        return EffectCommand(code: String(format: "%X", code), argument: argument)
    }

    private static func xmpString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { rawBuffer in
            let bytes = rawBuffer.prefix { $0 != 0 }
            return String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
        }
    }
}
