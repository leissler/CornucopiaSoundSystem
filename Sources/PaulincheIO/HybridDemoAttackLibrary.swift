import Foundation
import PaulincheCore

public enum HybridDemoAttackLibraryError: Error, LocalizedError, Equatable {
    case missingSamples([String])
    case incompleteAttackBank

    public var errorDescription: String? {
        switch self {
            case let .missingSamples(names):
                "Missing hybrid demo samples: \(names.joined(separator: ", "))"
            case .incompleteAttackBank:
                "The hybrid demo attack bank is incomplete"
        }
    }
}

/// Resolves the curated source material without copying copyrighted library
/// files into the app bundle. Only compact attack slices enter the song.
public enum HybridDemoAttackLibrary {
    private struct Specification {
        var role: HybridDemoAttackRole
        var relativePath: String
        var attackName: String
        var rootNote: Note
        var maximumDuration: TimeInterval
        var level: Double
        var crossfadeCycles: Int

        var fileName: String {
            URL(fileURLWithPath: relativePath).lastPathComponent
        }

        var sampleRelativePath: String {
            guard let range = relativePath.range(of: "Samples/") else { return relativePath }
            return String(relativePath[range.upperBound...])
        }
    }

    private static let specifications: [Specification] = [
        Specification(
            role: .bass,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Instruments/Bass/E-Bass Slap Samples/E-Bass Slap C2.wav",
            attackName: "Slap Bass Attack",
            rootNote: Note(.c, octave: 2),
            maximumDuration: 0.11,
            level: 0.9,
            crossfadeCycles: 2
        ),
        Specification(
            role: .piano,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Instruments/Keys/Piano 3 Samples/Piano 3 C4.wav",
            attackName: "Piano Hammer Attack",
            rootNote: Note(.c, octave: 4),
            maximumDuration: 0.13,
            level: 0.72,
            crossfadeCycles: 2
        ),
        Specification(
            role: .tines,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Instruments/Keys/Tines-EP 2 Samples/Tines-EP 2 C4.wav",
            attackName: "Electric Tine Attack",
            rootNote: Note(.c, octave: 4),
            maximumDuration: 0.14,
            level: 0.72,
            crossfadeCycles: 2
        ),
        Specification(
            role: .pluck,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Instruments/Guitar/Kora Short Samples/Kora C4.wav",
            attackName: "Kora Pluck Attack",
            rootNote: Note(.c, octave: 4),
            maximumDuration: 0.1,
            level: 0.82,
            crossfadeCycles: 1
        ),
        Specification(
            role: .bell,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Instruments/Mallet/Music Box Samples/MusicBox G4.wav",
            attackName: "Music Box Attack",
            rootNote: Note(.g, octave: 4),
            maximumDuration: 0.14,
            level: 0.76,
            crossfadeCycles: 2
        ),
        Specification(
            role: .kick,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Drums/Kick/Kick 909 3.wav",
            attackName: "909 Kick Attack",
            rootNote: Note(.c, octave: 3),
            maximumDuration: 0.055,
            level: 0.9,
            crossfadeCycles: 1
        ),
        Specification(
            role: .snare,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Drums/Snare/Snare 909 3.wav",
            attackName: "909 Snare Attack",
            rootNote: Note(.c, octave: 4),
            maximumDuration: 0.065,
            level: 0.78,
            crossfadeCycles: 1
        ),
        Specification(
            role: .hat,
            relativePath: "Maschine_2_Factory_Library138/Audio-Ressourcen/Samples/Drums/Hihat/ClosedHH 909 2.wav",
            attackName: "909 Closed Hat Attack",
            rootNote: Note(.c, octave: 6),
            maximumDuration: 0.028,
            level: 0.7,
            crossfadeCycles: 1
        ),
    ]

    public static func load(
        searchRoots: [URL],
        knownSampleURLs: [URL] = []
    ) throws -> HybridDemoAttackBank {
        let knownByFileName = Dictionary(grouping: knownSampleURLs) {
            $0.lastPathComponent.lowercased()
        }
        var missing: [String] = []
        var attacks: [HybridDemoAttackRole: WavetableAttack] = [:]

        for specification in specifications {
            guard let url = resolvedURL(
                for: specification,
                searchRoots: searchRoots,
                knownByFileName: knownByFileName
            ) else {
                missing.append(specification.fileName)
                continue
            }
            var sample = try SampleImporter.importSampleInstrument(from: url)
            sample.source = SampleSource(
                kind: .library,
                sourceID: specification.relativePath,
                detail: url.path
            )
            attacks[specification.role] = makeAttack(from: sample, specification: specification)
        }

        guard missing.isEmpty else { throw HybridDemoAttackLibraryError.missingSamples(missing) }
        guard let bank = HybridDemoAttackBank(attacks: attacks) else {
            throw HybridDemoAttackLibraryError.incompleteAttackBank
        }
        return bank
    }

    static func makeAttack(from sample: SampleInstrument, role: HybridDemoAttackRole) -> WavetableAttack {
        guard let specification = specifications.first(where: { $0.role == role }) else {
            preconditionFailure("Every hybrid demo role must have a specification")
        }
        return makeAttack(from: sample, specification: specification)
    }

    private static func makeAttack(
        from sample: SampleInstrument,
        specification: Specification
    ) -> WavetableAttack {
        let frames = transientFrames(
            from: sample.frames,
            sampleRate: sample.metadata.sampleRate,
            maximumDuration: specification.maximumDuration
        )
        return WavetableAttack(
            name: specification.attackName,
            metadata: SampleMetadata(
                frameCount: frames.count,
                sampleRate: sample.metadata.sampleRate,
                channelCount: 1
            ),
            frames: frames,
            source: sample.source,
            rootNote: specification.rootNote,
            fineTuneCents: sample.fineTuneCents,
            level: specification.level,
            crossfadeCycles: specification.crossfadeCycles
        )
    }

    private static func transientFrames(
        from sourceFrames: [Float],
        sampleRate: Double,
        maximumDuration: TimeInterval
    ) -> [Float] {
        guard !sourceFrames.isEmpty else { return [] }
        let peak = sourceFrames.lazy.map { abs($0) }.max() ?? 0
        let onsetThreshold = max(0.002, peak * 0.025)
        let onset = sourceFrames.firstIndex { abs($0) >= onsetThreshold } ?? 0
        let prerollFrames = max(1, Int(max(1, sampleRate) * 0.002))
        let start = max(0, onset - prerollFrames)
        let requestedCount = max(2, Int(max(1, sampleRate) * maximumDuration))
        let end = min(sourceFrames.count, start + requestedCount)
        var transient = Array(sourceFrames[start..<end])
        while transient.count < 2 {
            transient.append(0)
        }

        let transientPeak = transient.lazy.map { abs($0) }.max() ?? 0
        guard transientPeak > 0 else { return transient }
        let scale = min(1.5, 0.92 / transientPeak)
        return transient.map { min(1, max(-1, $0 * scale)) }
    }

    private static func resolvedURL(
        for specification: Specification,
        searchRoots: [URL],
        knownByFileName: [String: [URL]]
    ) -> URL? {
        let fileManager = FileManager.default
        if let known = knownByFileName[specification.fileName.lowercased()]?.first,
           fileManager.fileExists(atPath: known.path) {
            return known
        }

        for root in searchRoots {
            let candidates = [
                root.appendingPathComponent(specification.relativePath),
                root.appendingPathComponent("Audio-Ressourcen/Samples/\(specification.sampleRelativePath)"),
                root.appendingPathComponent("Samples/\(specification.sampleRelativePath)"),
                root.appendingPathComponent(specification.sampleRelativePath),
            ]
            if let match = candidates.first(where: { fileManager.fileExists(atPath: $0.path) }) {
                return match
            }
        }
        return nil
    }
}
