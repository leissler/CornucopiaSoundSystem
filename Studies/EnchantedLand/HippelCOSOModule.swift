import Foundation

/// A Jochen Hippel COSO module (`.hipc`) with embedded sample data, parsed
/// after the layout NostalgicPlayer's Hippel player reads. Only the default
/// COSO player variant (the one without a checksum special case) is accepted,
/// because the voice simulation reproduces exactly that variant's effects.
struct HippelCOSOModule {
    enum ParseError: Error, CustomStringConvertible {
        case notCOSO
        case truncated(String)
        case externalSampleData
        case unsupportedPlayerVariant(checksum: Int)

        var description: String {
            switch self {
                case .notCOSO: "not a COSO/TFMX module"
                case let .truncated(section): "truncated \(section)"
                case .externalSampleData: "samples live in an external .samp file, which this study does not read"
                case let .unsupportedPlayerVariant(checksum): "player variant with checksum \(checksum) is not the default COSO player"
            }
        }
    }

    struct Envelope {
        var speed: Int
        var frequencyNumber: Int
        var vibratoSpeed: Int
        var vibratoDepth: Int
        var vibratoDelay: Int
        var table: [UInt8]
    }

    struct PositionVoice {
        var track: Int
        var noteTranspose: Int
        /// Either an envelope transpose (0...127) or, with bit 7 set, a
        /// position command (volume fade, speed, restart).
        var envelopeTransposeByte: UInt8
    }

    struct SubSong {
        var startPosition: Int
        /// Exclusive: reaching it wraps the song to `startPosition`.
        var endPosition: Int
        var speed: Int
    }

    struct Sample {
        var data: [Int8]
        var loopStart: Int
        var loopLength: Int
    }

    /// The player's note table: 48 ProTracker periods, a clamp block and a
    /// low octave that note bytes 60...71 reach.
    static let periods: [Int] = [
        1712, 1616, 1524, 1440, 1356, 1280, 1208, 1140, 1076, 1016, 960, 906,
        856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
        428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
        214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113,
        113, 113, 113, 113, 113, 113, 113, 113, 113, 113, 113, 113,
        3424, 3232, 3048, 2880, 2712, 2560, 2416, 2280, 2152, 2032, 1920, 1812,
    ]
    static let paulaClock = 3_546_895.0

    /// Checksums NostalgicPlayer maps to older COSO players with different
    /// vibrato, portamento and sample-slide semantics.
    private static let specialVariantChecksums: Set<Int> = [
        22660, 22670, 18845, 30015, 22469, 3549, 16948, 18337, 13704,
        18548, 13928, 8764, 17244, 11397, 14496, 14394, 13578, 6524,
    ]

    let frequencies: [[UInt8]]
    let envelopes: [Envelope]
    let tracks: [[UInt8]]
    let positions: [[PositionVoice]]
    let songs: [SubSong]
    let samples: [Sample]

    static func period(forNote note: Int) -> Int {
        periods[min(periods.count - 1, max(0, note))]
    }

    init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 64, Array(bytes[0..<4]) == Array("COSO".utf8), Array(bytes[32..<36]) == Array("TFMX".utf8)
        else { throw ParseError.notCOSO }

        func u16(_ offset: Int) throws -> Int {
            guard offset >= 0, offset + 2 <= bytes.count else { throw ParseError.truncated("word at \(offset)") }
            return Int(bytes[offset]) << 8 | Int(bytes[offset + 1])
        }
        func u32(_ offset: Int) throws -> Int {
            try u16(offset) << 16 | u16(offset + 2)
        }
        func i8(_ offset: Int) throws -> Int {
            guard offset >= 0, offset < bytes.count else { throw ParseError.truncated("byte at \(offset)") }
            return Int(Int8(bitPattern: bytes[offset]))
        }
        func slice(_ start: Int, _ length: Int, _ section: String) throws -> [UInt8] {
            guard start >= 0, length >= 0, start + length <= bytes.count else { throw ParseError.truncated(section) }
            return Array(bytes[start..<(start + length)])
        }

        let sectionOffsets = try (0..<7).map { try u32(4 + $0 * 4) }
        let (frequenciesOffset, envelopesOffset, tracksOffset, positionsOffset) =
            (sectionOffsets[0], sectionOffsets[1], sectionOffsets[2], sectionOffsets[3])
        let (subSongsOffset, sampleInfoOffset, sampleDataOffset) = (sectionOffsets[4], sectionOffsets[5], sectionOffsets[6])
        let checksum = sectionOffsets.reduce(0, +) + Int(bytes[47])
        guard !Self.specialVariantChecksums.contains(checksum) else {
            throw ParseError.unsupportedPlayerVariant(checksum: checksum)
        }
        guard sampleDataOffset != bytes.count else { throw ParseError.externalSampleData }

        let frequencyCount = try u16(36) + 1
        let envelopeCount = try u16(38) + 1
        let trackCount = try u16(40) + 1
        let positionCount = try u16(42) + 1
        let subSongCount = try u16(48)
        let sampleCount = try u16(50)

        // Empty table entries borrow the length up to the next non-empty one,
        // exactly as the original loader does.
        func table(at offset: Int, count: Int, end: Int, minimumLength: Int, section: String) throws -> [[UInt8]] {
            var starts = try (0..<count).map { try u16(offset + $0 * 2) }
            starts.append(end)
            return try (0..<count).map { index in
                var length = starts[index + 1] - starts[index]
                var lookahead = 2
                while length == 0, index + lookahead <= count {
                    length = starts[index + lookahead] - starts[index]
                    lookahead += 1
                }
                guard length >= minimumLength else { return [] }
                return try slice(starts[index], length, "\(section) \(index)")
            }
        }

        frequencies = try table(at: frequenciesOffset, count: frequencyCount, end: envelopesOffset, minimumLength: 1, section: "frequency sequence")
        envelopes = try table(at: envelopesOffset, count: envelopeCount, end: tracksOffset, minimumLength: 5, section: "volume sequence")
            .map { raw in
                guard raw.count >= 5 else {
                    return Envelope(speed: 1, frequencyNumber: 0, vibratoSpeed: 0, vibratoDepth: 0, vibratoDelay: 0, table: [0, 0xe1])
                }
                return Envelope(speed: Int(raw[0]), frequencyNumber: Int(raw[1]), vibratoSpeed: Int(raw[2]),
                                vibratoDepth: Int(raw[3]), vibratoDelay: Int(raw[4]), table: Array(raw[5...]))
            }

        var trackStarts = try (0..<trackCount).map { try u16(tracksOffset + $0 * 2) }
        trackStarts.append(positionsOffset)
        tracks = try (0..<trackCount).map { try slice(trackStarts[$0], max(0, trackStarts[$0 + 1] - trackStarts[$0]), "track \($0)") }

        positions = try (0..<positionCount).map { position in
            try (0..<4).map { voice in
                let offset = positionsOffset + (position * 4 + voice) * 3
                return PositionVoice(track: Int(try slice(offset, 1, "position")[0]),
                                     noteTranspose: try i8(offset + 1),
                                     envelopeTransposeByte: try slice(offset + 2, 1, "position")[0])
            }
        }

        songs = try (0..<subSongCount).compactMap { index in
            let offset = subSongsOffset + index * 6
            let song = SubSong(startPosition: try u16(offset), endPosition: try u16(offset + 2) + 1, speed: try u16(offset + 4))
            guard song.speed != 0, song.startPosition <= song.endPosition, song.startPosition < positionCount else { return nil }
            return song
        }

        samples = try (0..<sampleCount).map { index in
            let offset = sampleInfoOffset + index * 10
            let start = try u32(offset)
            let length = try u16(offset + 4) * 2
            let loopStart = try u16(offset + 6) & ~1
            var loopLength = try u16(offset + 8) * 2
            if loopStart + loopLength > length { loopLength = max(0, length - loopStart) }
            let raw = try slice(sampleDataOffset + start, length, "sample \(index)")
            return Sample(data: raw.map { Int8(bitPattern: $0) }, loopStart: loopStart, loopLength: loopLength)
        }
    }
}
