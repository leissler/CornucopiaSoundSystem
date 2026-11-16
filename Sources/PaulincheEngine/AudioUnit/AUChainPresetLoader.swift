import Foundation

/// Turns a stored `AUChainPreset` back into live `AudioUnitInstance`s.
/// Components can be uninstalled since the preset was saved — those slots are
/// skipped and reported by name, everything still available loads normally.
public enum AUChainPresetLoader {
    public struct LoadedSlot: Sendable {
        public let descriptor: AudioUnitDescriptor
        public let instance: AudioUnitInstance
        public let isBypassed: Bool
    }

    public struct Result: Sendable {
        public var instrument: AudioUnitInstance?
        public var effects: [LoadedSlot] = []
        public var missingPluginNames: [String] = []
    }

    public static func load(_ preset: AUChainPreset, includeInstrument: Bool) async -> Result {
        var result = Result()
        if includeInstrument, let slot = preset.instrument {
            if let instance = await instantiate(slot) {
                result.instrument = instance
            } else {
                result.missingPluginNames.append(slot.descriptor.name)
            }
        }
        for slot in preset.effects {
            if let instance = await instantiate(slot) {
                result.effects.append(LoadedSlot(
                    descriptor: slot.descriptor,
                    instance: instance,
                    isBypassed: slot.isBypassed
                ))
            } else {
                result.missingPluginNames.append(slot.descriptor.name)
            }
        }
        return result
    }

    private static func instantiate(_ slot: AUChainPreset.Slot) async -> AudioUnitInstance? {
        guard let instance = try? await AudioUnitInstance.instantiate(slot.descriptor) else { return nil }
        instance.applyStateData(slot.stateData)
        return instance
    }
}
