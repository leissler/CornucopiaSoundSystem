import Foundation

/// A saved AU chain: an optional instrument plus ordered effects, each as
/// component identity + captured `fullState`. Stored in the user library
/// (not in songs) — the referenced plugins are machine-specific, and a song
/// must stay loadable on a machine without them.
public struct AUChainPreset: Codable, Equatable, Identifiable, Sendable {
    public struct Slot: Codable, Equatable, Sendable {
        public var descriptor: AudioUnitDescriptor
        /// The AU's `fullState` as a binary plist (`AudioUnitInstance.stateData()`).
        public var stateData: Data?
        public var isBypassed: Bool

        public init(descriptor: AudioUnitDescriptor, stateData: Data?, isBypassed: Bool = false) {
            self.descriptor = descriptor
            self.stateData = stateData
            self.isBypassed = isBypassed
        }
    }

    public var id: UUID
    public var name: String
    /// Nil for pure effect-chain presets (the sample bake sheet saves these);
    /// the AU Studio saves instrument + effects.
    public var instrument: Slot?
    public var effects: [Slot]

    public init(id: UUID = UUID(), name: String, instrument: Slot? = nil, effects: [Slot]) {
        self.id = id
        self.name = name
        self.instrument = instrument
        self.effects = effects
    }
}
