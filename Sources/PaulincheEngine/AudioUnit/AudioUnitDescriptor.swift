import AudioToolbox
import AVFoundation

/// A discovered AudioUnit component — effect or instrument — not yet
/// instantiated. Stores the raw component identity as plain integers (not the
/// `AudioComponentDescription` C struct) so this stays trivially `Sendable`
/// across discovery, which may run off the main actor.
public struct AudioUnitDescriptor: Identifiable, Hashable, Sendable, Codable {
    /// `id` is derived from the component identity, so only that identity and
    /// the display strings are stored.
    private enum CodingKeys: String, CodingKey {
        case name
        case manufacturerName
        case typeName
        case componentType
        case componentSubType
        case componentManufacturer
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try container.decode(String.self, forKey: .name),
            manufacturerName: try container.decode(String.self, forKey: .manufacturerName),
            typeName: try container.decodeIfPresent(String.self, forKey: .typeName) ?? "",
            componentType: try container.decode(UInt32.self, forKey: .componentType),
            componentSubType: try container.decode(UInt32.self, forKey: .componentSubType),
            componentManufacturer: try container.decode(UInt32.self, forKey: .componentManufacturer)
        )
    }

    public let id: String
    public let name: String
    public let manufacturerName: String
    public let typeName: String
    let componentType: UInt32
    let componentSubType: UInt32
    let componentManufacturer: UInt32

    init(component: AVAudioUnitComponent) {
        let description = component.audioComponentDescription
        self.init(
            name: component.name,
            manufacturerName: component.manufacturerName,
            typeName: component.typeName,
            componentType: description.componentType,
            componentSubType: description.componentSubType,
            componentManufacturer: description.componentManufacturer
        )
    }

    /// Raw-identity initializer for descriptors restored from storage (chain
    /// presets). The component may no longer be installed — instantiation is
    /// where that surfaces, not here.
    public init(
        name: String,
        manufacturerName: String,
        typeName: String,
        componentType: UInt32,
        componentSubType: UInt32,
        componentManufacturer: UInt32
    ) {
        self.componentType = componentType
        self.componentSubType = componentSubType
        self.componentManufacturer = componentManufacturer
        self.id = "\(componentType)-\(componentSubType)-\(componentManufacturer)"
        self.name = name
        self.manufacturerName = manufacturerName
        self.typeName = typeName
    }

    func makeComponentDescription() -> AudioComponentDescription {
        AudioComponentDescription(
            componentType: componentType,
            componentSubType: componentSubType,
            componentManufacturer: componentManufacturer,
            componentFlags: 0,
            componentFlagsMask: 0
        )
    }
}
