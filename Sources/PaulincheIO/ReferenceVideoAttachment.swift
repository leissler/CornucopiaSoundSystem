import Foundation

/// A machine-local reference, stored with workspace state rather than song data.
public struct ReferenceVideoAttachment: Codable, Equatable, Sendable {
    public var url: URL
    public var bookmark: Data?
    /// Video time at song time zero. Positive values skip the video's lead-in.
    public var offsetSeconds: Double

    public init(url: URL, bookmark: Data? = nil, offsetSeconds: Double = 0) {
        self.url = url
        self.bookmark = bookmark
        self.offsetSeconds = offsetSeconds.isFinite ? min(86_400, max(-86_400, offsetSeconds)) : 0
    }

    public func videoTime(songSeconds: Double, duration: Double, zeroSeconds: Double = 0) -> Double {
        let start = min(max(0, duration), max(0, zeroSeconds))
        return min(max(0, duration), max(start, start + songSeconds + offsetSeconds))
    }
}
