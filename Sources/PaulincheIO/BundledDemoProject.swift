import Foundation
import PaulincheCore

/// Editable native projects shipped with the app, including all instrument data.
public enum BundledDemoProject: String, CaseIterable, Sendable {
    case vectorFlight = "Vector Flight"

    public func loadSong() throws -> PaulincheSong {
        guard let url = Bundle.module.url(forResource: rawValue, withExtension: "paulinche") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try PaulincheProjectCodec.decode(Data(contentsOf: url))
    }
}
