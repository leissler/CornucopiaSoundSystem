import Foundation

public enum OCSDisplayMode: String, Codable, CaseIterable, Sendable {
    case debug
    case showcase

    public var title: String {
        switch self {
            case .debug:
                "Debug Display"
            case .showcase:
                "Showcase Display"
        }
    }

    public var summary: String {
        switch self {
            case .debug:
                "Naked diagnostic meters and binary playback telemetry."
            case .showcase:
                "Three-bitplane Cornucopia artwork with a live musical HUD."
        }
    }
}
