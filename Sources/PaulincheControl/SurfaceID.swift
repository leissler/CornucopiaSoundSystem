import Foundation

/// Stable identity of one physical control surface endpoint. Input provenance
/// and per-surface connection state key on it, so a release on one device can
/// never complete a press on the other and diagnostics always name their
/// source.
public struct SurfaceID: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let kontrol = SurfaceID(rawValue: "kontrol")
    public static let maschine = SurfaceID(rawValue: "maschine")

    public var description: String { rawValue }
}
