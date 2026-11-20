import Foundation
import PaulincheCore

/// Editable native projects shipped with the app, including all instrument data.
public enum BundledDemoProject: String, CaseIterable, Sendable {
    case vectorFlight = "Vector Flight"
    case glassTide = "Glass Tide"
    case tiedLines = "Tied Lines"

    /// What each project demonstrates, for menu help and status lines.
    public var summary: String {
        switch self {
            case .vectorFlight: "Song bank motion and hybrid drums"
            case .glassTide: "Sample-window banks scanning computed PCM"
            case .tiedLines: "Legato ties next to retriggers and glides"
        }
    }

    public func loadSong() throws -> PaulincheSong {
        guard let url = Bundle.module.url(forResource: rawValue, withExtension: "paulinche") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try PaulincheProjectCodec.decode(Data(contentsOf: url))
    }
}
