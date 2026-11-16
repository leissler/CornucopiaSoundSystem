import AVFoundation
import Foundation
import PaulincheCore

public enum SampleImporter {
    public enum ImportError: Error, Equatable {
        case unsupportedChannelCount(Int)
        case unreadableBuffer
    }

    public static func importSampleInstrument(from url: URL, name: String? = nil) throws -> SampleInstrument {
        let wavMetadata = WAVSampleMetadata(url: url)
        let fileName = url.deletingPathExtension().lastPathComponent
        let resolvedName = name ?? wavMetadata?.paulincheMetadata?.name ?? fileName
        let namedRootNote = rootNoteCandidate(in: resolvedName) ?? rootNoteCandidate(in: fileName)
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw ImportError.unreadableBuffer
        }
        try file.read(into: buffer)
        return try importSampleInstrument(
            from: buffer,
            name: resolvedName,
            explicitName: name,
            wavMetadata: wavMetadata,
            namedRootNote: namedRootNote
        )
    }

    public static func importSampleInstrument(from buffer: AVAudioPCMBuffer, name: String) throws -> SampleInstrument {
        try importSampleInstrument(
            from: buffer,
            name: name,
            explicitName: name,
            wavMetadata: nil,
            namedRootNote: rootNoteCandidate(in: name)
        )
    }

    public static func detectedRootNote(for instrument: SampleInstrument) -> Note? {
        rootNoteCandidate(for: instrument)
            ?? estimatedRootNote(frames: instrument.frames, sampleRate: instrument.metadata.sampleRate)
    }

    private static func importSampleInstrument(
        from buffer: AVAudioPCMBuffer,
        name: String,
        explicitName: String?,
        wavMetadata: WAVSampleMetadata?,
        namedRootNote: Note?
    ) throws -> SampleInstrument {
        let channelCount = Int(buffer.format.channelCount)
        guard channelCount > 0 else { throw ImportError.unsupportedChannelCount(channelCount) }
        guard let channelData = buffer.floatChannelData else { throw ImportError.unreadableBuffer }

        let frameCount = Int(buffer.frameLength)
        var monoFrames = Array(repeating: Float(0), count: frameCount)
        for frame in 0..<frameCount {
            var sum: Float = 0
            for channel in 0..<channelCount {
                sum += channelData[channel][frame]
            }
            monoFrames[frame] = min(1, max(-1, sum / Float(channelCount)))
        }

        let metadata = SampleMetadata(
            frameCount: frameCount,
            sampleRate: buffer.format.sampleRate,
            channelCount: channelCount
        )
        let imported = SampleInstrument(
            name: name,
            metadata: metadata,
            frames: monoFrames,
            source: SampleSource(kind: .file),
            rootNote: wavMetadata?.rootNote
                ?? namedRootNote
                ?? estimatedRootNote(frames: monoFrames, sampleRate: buffer.format.sampleRate)
                ?? Note(.c, octave: 4),
            fineTuneCents: wavMetadata?.fineTuneCents ?? 0,
            loop: wavMetadata?.normalizedLoop(frameCount: frameCount)
        )
        if let paulincheMetadata = wavMetadata?.paulincheMetadata {
            return paulincheMetadata.applying(to: imported, explicitName: explicitName)
        }
        return imported
    }

    private static func estimatedRootNote(frames: [Float], sampleRate: Double) -> Note? {
        guard sampleRate > 0, frames.count > 256 else { return nil }
        let analysisCount = min(frames.count, Int(sampleRate * 0.25))
        let window = Array(frames.prefix(analysisCount))
        let peak = window.lazy.map { abs($0) }.max() ?? 0
        guard peak > 0.03 else { return nil }

        let minimumFrequency = 55.0
        let maximumFrequency = 1_500.0
        let minimumLag = max(1, Int(sampleRate / maximumFrequency))
        let maximumLag = min(max(minimumLag + 1, Int(sampleRate / minimumFrequency)), max(1, window.count / 2))
        guard maximumLag > minimumLag else { return nil }

        var scoredLags: [(lag: Int, score: Double)] = []
        var bestScore = -Double.greatestFiniteMagnitude
        for lag in minimumLag...maximumLag {
            var correlation = 0.0
            var energyA = 0.0
            var energyB = 0.0
            let count = window.count - lag
            guard count > 0 else { continue }
            let stride = max(1, count / 2_048)
            var index = 0
            while index < count {
                let a = Double(window[index])
                let b = Double(window[index + lag])
                correlation += a * b
                energyA += a * a
                energyB += b * b
                index += stride
            }
            guard energyA > 0, energyB > 0 else { continue }
            let score = correlation / sqrt(energyA * energyB)
            scoredLags.append((lag, score))
            if score > bestScore {
                bestScore = score
            }
        }

        guard bestScore > 0.35 else { return nil }
        let candidates = pitchCandidates(
            scoredLags: scoredLags,
            bestScore: bestScore,
            window: window,
            sampleRate: sampleRate
        )
        let bestLag = candidates.max(by: { $0.weightedScore < $1.weightedScore })?.lag
            ?? scoredLags.max(by: { $0.score < $1.score })?.lag
            ?? minimumLag
        let frequency = sampleRate / Double(bestLag)
        let midiNote = Int((69 + (12 * log2(frequency / 440.0))).rounded())
        return Note(midiNote: min(127, max(0, midiNote)))
    }

    private static func rootNoteCandidate(for instrument: SampleInstrument) -> Note? {
        if let note = rootNoteCandidate(in: instrument.name) {
            return note
        }
        if let note = rootNoteCandidate(in: instrument.source?.sourceID) {
            return note
        }
        if let detail = instrument.source?.detail {
            return rootNoteCandidate(in: URL(fileURLWithPath: detail).deletingPathExtension().lastPathComponent)
                ?? rootNoteCandidate(in: detail)
        }
        return nil
    }

    private static func rootNoteCandidate(in text: String?) -> Note? {
        guard let text, !text.isEmpty else { return nil }
        let scalars = Array(text.unicodeScalars)
        var index = scalars.startIndex
        while index < scalars.endIndex {
            defer { index += 1 }
            guard isNoteBoundaryBefore(index, in: scalars),
                  let basePitchClass = pitchClass(from: scalars[index])
            else { continue }

            var pitchClass = basePitchClass
            var cursor = index + 1
            if cursor < scalars.endIndex {
                if isSharp(scalars[cursor]) {
                    pitchClass = transposed(pitchClass, by: 1)
                    cursor += 1
                } else if isFlat(scalars[cursor]) {
                    pitchClass = transposed(pitchClass, by: -1)
                    cursor += 1
                }
            }

            guard let parsed = octaveCandidates(in: scalars, startingAt: cursor) else { continue }
            for octave in parsed.octaves {
                let note = Note(pitchClass, octave: octave)
                guard (0...127).contains(note.midiNote),
                      isNoteBoundaryAfter(parsed.endIndex, in: scalars)
                else { continue }
                return note
            }
        }
        return nil
    }

    private static func pitchClass(from scalar: UnicodeScalar) -> PitchClass? {
        switch scalar.value {
            case 65, 97: return .a
            case 66, 98: return .b
            case 67, 99: return .c
            case 68, 100: return .d
            case 69, 101: return .e
            case 70, 102: return .f
            case 71, 103: return .g
            default: return nil
        }
    }

    private static func octaveCandidates(in scalars: [UnicodeScalar], startingAt startIndex: Int) -> (octaves: [Int], endIndex: Int)? {
        var cursor = startIndex
        var isNegative = false
        if cursor < scalars.endIndex, scalars[cursor] == "-" {
            isNegative = true
            cursor += 1
        }
        guard cursor < scalars.endIndex, let firstDigit = digitValue(scalars[cursor]) else { return nil }
        var value = firstDigit
        cursor += 1
        while cursor < scalars.endIndex, let digit = digitValue(scalars[cursor]) {
            value = (value * 10) + digit
            cursor += 1
        }
        if isNegative {
            return ([-value, value], cursor)
        }
        return ([value], cursor)
    }

    private static func digitValue(_ scalar: UnicodeScalar) -> Int? {
        guard (48...57).contains(scalar.value) else { return nil }
        return Int(scalar.value - 48)
    }

    private static func transposed(_ pitchClass: PitchClass, by semitones: Int) -> PitchClass {
        let rawValue = (pitchClass.rawValue + semitones + 12) % 12
        return PitchClass(rawValue: rawValue) ?? pitchClass
    }

    private static func isSharp(_ scalar: UnicodeScalar) -> Bool {
        scalar == "#" || scalar == "♯"
    }

    private static func isFlat(_ scalar: UnicodeScalar) -> Bool {
        scalar == "b" || scalar == "B" || scalar == "♭"
    }

    private static func isNoteBoundaryBefore(_ index: Int, in scalars: [UnicodeScalar]) -> Bool {
        index == scalars.startIndex || isNoteBoundary(scalars[index - 1])
    }

    private static func isNoteBoundaryAfter(_ index: Int, in scalars: [UnicodeScalar]) -> Bool {
        index == scalars.endIndex || isNoteBoundary(scalars[index])
    }

    private static func isNoteBoundary(_ scalar: UnicodeScalar) -> Bool {
        if CharacterSet.alphanumerics.contains(scalar) {
            return false
        }
        return !isSharp(scalar) && !isFlat(scalar)
    }

    private static func pitchCandidates(
        scoredLags: [(lag: Int, score: Double)],
        bestScore: Double,
        window: [Float],
        sampleRate: Double
    ) -> [PitchCandidate] {
        let correlationThreshold = max(0.35, bestScore * 0.5)
        var candidates: [PitchCandidate] = []
        for index in scoredLags.indices.dropFirst().dropLast() {
            let previous = scoredLags[index - 1].score
            let current = scoredLags[index].score
            let next = scoredLags[index + 1].score
            guard current >= correlationThreshold, current >= previous, current >= next else { continue }
            let lag = scoredLags[index].lag
            let frequency = sampleRate / Double(lag)
            candidates.append(PitchCandidate(
                lag: lag,
                correlationScore: current,
                spectralMagnitude: spectralMagnitude(window: window, sampleRate: sampleRate, frequency: frequency)
            ))
        }

        let maximumMagnitude = candidates.lazy.map(\.spectralMagnitude).max() ?? 0
        guard maximumMagnitude > 0 else { return candidates }
        return candidates.map { candidate in
            let normalizedMagnitude = candidate.spectralMagnitude / maximumMagnitude
            return PitchCandidate(
                lag: candidate.lag,
                correlationScore: candidate.correlationScore,
                spectralMagnitude: candidate.spectralMagnitude,
                weightedScore: candidate.correlationScore * pow(normalizedMagnitude, 0.75)
            )
        }
    }

    private static func spectralMagnitude(window: [Float], sampleRate: Double, frequency: Double) -> Double {
        guard window.count > 1, sampleRate > 0, frequency > 0, frequency < sampleRate / 2 else { return 0 }
        let bin = max(1, Int((Double(window.count) * frequency / sampleRate).rounded()))
        let omega = 2.0 * Double.pi * Double(bin) / Double(window.count)
        let coefficient = 2.0 * cos(omega)
        let windowDenominator = Double(max(1, window.count - 1))
        var s0 = 0.0
        var s1 = 0.0
        var s2 = 0.0
        for (index, sample) in window.enumerated() {
            let position = Double(index) / windowDenominator
            let envelope = 0.5 - (0.5 * cos(2.0 * Double.pi * position))
            s0 = (Double(sample) * envelope) + (coefficient * s1) - s2
            s2 = s1
            s1 = s0
        }
        return sqrt(max(0, (s1 * s1) + (s2 * s2) - (coefficient * s1 * s2)))
    }
}

private struct PitchCandidate {
    var lag: Int
    var correlationScore: Double
    var spectralMagnitude: Double
    var weightedScore: Double

    init(lag: Int, correlationScore: Double, spectralMagnitude: Double, weightedScore: Double? = nil) {
        self.lag = lag
        self.correlationScore = correlationScore
        self.spectralMagnitude = spectralMagnitude
        self.weightedScore = weightedScore ?? correlationScore
    }
}

private struct WAVSampleMetadata {
    var rootNote: Note?
    var fineTuneCents: Int
    var loop: SampleLoop?
    var paulincheMetadata: PaulincheWAVSampleMetadata?

    init?(url: URL) {
        guard url.pathExtension.lowercased() == "wav",
              let data = try? Data(contentsOf: url),
              data.count >= 12,
              data.fourCC(at: 0) == "RIFF",
              data.fourCC(at: 8) == "WAVE"
        else { return nil }

        var rootNote: Note?
        var fineTuneCents = 0
        var loop: SampleLoop?
        var paulincheMetadata: PaulincheWAVSampleMetadata?

        for chunk in data.riffChunks() {
            switch chunk.id {
                case "smpl":
                    guard chunk.size >= 36,
                          let unityNote = data.uint32LE(at: chunk.offset + 12),
                          let pitchFraction = data.uint32LE(at: chunk.offset + 16),
                          let loopCount = data.uint32LE(at: chunk.offset + 28)
                    else { continue }

                    rootNote = Note(midiNote: Int(min(127, unityNote)))
                    fineTuneCents = Self.cents(fromMIDIPitchFraction: pitchFraction)

                    if loopCount > 0,
                       chunk.size >= 60,
                       let startFrame = data.uint32LE(at: chunk.offset + 36 + 8),
                       let inclusiveEndFrame = data.uint32LE(at: chunk.offset + 36 + 12) {
                        loop = SampleLoop(
                            startFrame: Int(startFrame),
                            endFrame: Int(inclusiveEndFrame) + 1
                        )
                    }
                case "plnc":
                    paulincheMetadata = PaulincheWAVSampleMetadata(chunkData: data[chunk.offset..<(chunk.offset + chunk.size)])
                default:
                    continue
            }
        }

        guard rootNote != nil || loop != nil || fineTuneCents != 0 || paulincheMetadata != nil else { return nil }
        self.rootNote = rootNote
        self.fineTuneCents = fineTuneCents
        self.loop = loop
        self.paulincheMetadata = paulincheMetadata
    }

    func normalizedLoop(frameCount: Int) -> SampleLoop? {
        guard let loop, frameCount > 1 else { return nil }
        let start = min(max(0, loop.startFrame), frameCount - 1)
        let end = min(max(start + 1, loop.endFrame), frameCount)
        guard end > start else { return nil }
        return SampleLoop(startFrame: start, endFrame: end)
    }

    private static func cents(fromMIDIPitchFraction pitchFraction: UInt32) -> Int {
        let cents = (Double(pitchFraction) / 4_294_967_296.0) * 100.0
        return min(100, max(-100, Int(cents.rounded())))
    }
}

private struct RIFFChunk {
    var id: String
    var offset: Int
    var size: Int
}

private extension Data {
    func riffChunks() -> [RIFFChunk] {
        var chunks: [RIFFChunk] = []
        var offset = 12
        while offset + 8 <= count {
            guard let id = fourCC(at: offset),
                  let size = uint32LE(at: offset + 4)
            else { break }
            let bodyOffset = offset + 8
            let bodySize = Int(size)
            guard bodyOffset + bodySize <= count else { break }
            chunks.append(RIFFChunk(id: id, offset: bodyOffset, size: bodySize))
            offset = bodyOffset + bodySize + (bodySize % 2)
        }
        return chunks
    }

    func fourCC(at offset: Int) -> String? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        return String(bytes: self[offset..<(offset + 4)], encoding: .ascii)
    }

    func uint32LE(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        return UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }
}
