import AudioToolbox
import AVFoundation

/// Lists installed AudioUnits via `AVAudioUnitComponentManager` — the only
/// discovery mechanism needed; both AUv2 and AUv3 components show up here
/// uniformly.
public enum AudioUnitDiscovery {
    /// Effects: `kAudioUnitType_Effect` plus `kAudioUnitType_MusicEffect`
    /// (some effects register as music effects because they also respond to
    /// MIDI, e.g. tempo-synced modulation) — merged into one list.
    public static func effects() -> [AudioUnitDescriptor] {
        components(types: [kAudioUnitType_Effect, kAudioUnitType_MusicEffect])
    }

    /// Instruments: `kAudioUnitType_MusicDevice`.
    public static func instruments() -> [AudioUnitDescriptor] {
        components(types: [kAudioUnitType_MusicDevice])
    }

    private static func components(types: [OSType]) -> [AudioUnitDescriptor] {
        let manager = AVAudioUnitComponentManager.shared()
        var seenIDs = Set<String>()
        var result: [AudioUnitDescriptor] = []

        for type in types {
            // Zero subtype/manufacturer is the documented wildcard: match every
            // component of this type regardless of vendor.
            let description = AudioComponentDescription(
                componentType: type,
                componentSubType: 0,
                componentManufacturer: 0,
                componentFlags: 0,
                componentFlagsMask: 0
            )
            for component in manager.components(matching: description) {
                let descriptor = AudioUnitDescriptor(component: component)
                guard seenIDs.insert(descriptor.id).inserted else { continue }
                result.append(descriptor)
            }
        }

        return result.sorted {
            ($0.manufacturerName, $0.name) < ($1.manufacturerName, $1.name)
        }
    }
}
