import Foundation

/// Portable, non-destructive source trim. Copy the sidecar together with the
/// video; the movie's bytes, timestamps and resource forks stay untouched.
public enum ReferenceVideoCueStore {
    public enum StoreError: Error, Equatable {
        case unsupportedVersion(Int)
        case videoChanged
        case invalidPosition
    }

    public static func sidecarURL(for videoURL: URL) -> URL {
        videoURL.appendingPathExtension("paulinche-video.json")
    }

    public static func load(for videoURL: URL, duration: Double) throws -> Double? {
        let url = sidecarURL(for: videoURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let cue = try JSONDecoder().decode(Cue.self, from: Data(contentsOf: url))
        guard cue.formatVersion == 1 else { throw StoreError.unsupportedVersion(cue.formatVersion) }
        guard cue.sourceByteCount == (try byteCount(for: videoURL)),
              abs(cue.sourceDurationSeconds - duration) < 0.01 else { throw StoreError.videoChanged }
        try validate(zeroSeconds: cue.zeroSeconds, duration: duration)
        return cue.zeroSeconds
    }

    public static func save(zeroSeconds: Double, for videoURL: URL, duration: Double) throws {
        try validate(zeroSeconds: zeroSeconds, duration: duration)
        let cue = Cue(
            formatVersion: 1,
            sourceByteCount: try byteCount(for: videoURL),
            sourceDurationSeconds: duration,
            zeroSeconds: zeroSeconds
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cue).write(to: sidecarURL(for: videoURL), options: .atomic)
    }

    private static func validate(zeroSeconds: Double, duration: Double) throws {
        guard duration.isFinite, duration > 0, zeroSeconds.isFinite,
              zeroSeconds >= 0, zeroSeconds < duration else { throw StoreError.invalidPosition }
    }

    private static func byteCount(for url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber else { throw CocoaError(.fileReadUnknown) }
        return size.intValue
    }

    private struct Cue: Codable {
        var formatVersion: Int
        var sourceByteCount: Int
        var sourceDurationSeconds: Double
        var zeroSeconds: Double
    }
}
