import Foundation
import Observation

/// User library of AU chain presets: one binary-plist file per preset in
/// Application Support (state blobs of big synth patches are megabyte-scale;
/// per-file storage keeps a single save cheap and a single corrupt file from
/// taking the library down). Saving under an existing name replaces that
/// preset — the common "update my chain" expectation.
@MainActor
@Observable
public final class AUChainPresetStore {
    public private(set) var presets: [AUChainPreset] = []

    @ObservationIgnored private let directory: URL
    @ObservationIgnored private let fileManager = FileManager.default

    public init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
        reload()
    }

    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Paulinche/AUChainPresets", isDirectory: true)
    }

    public func save(_ preset: AUChainPreset) throws {
        var preset = preset
        // Same-name saves replace: adopt the existing preset's identity so
        // its file is overwritten instead of accumulating a duplicate.
        if let existing = presets.first(where: { $0.name.localizedCaseInsensitiveCompare(preset.name) == .orderedSame }) {
            preset.id = existing.id
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(preset).write(to: fileURL(for: preset.id), options: .atomic)
        presets.removeAll { $0.id == preset.id }
        presets.append(preset)
        sortPresets()
    }

    public func delete(_ id: UUID) {
        try? fileManager.removeItem(at: fileURL(for: id))
        presets.removeAll { $0.id == id }
    }

    private func reload() {
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = PropertyListDecoder()
        presets = files
            .filter { $0.pathExtension == Self.fileExtension }
            .compactMap { file in
                guard let data = try? Data(contentsOf: file) else { return nil }
                return try? decoder.decode(AUChainPreset.self, from: data)
            }
        sortPresets()
    }

    private func sortPresets() {
        presets.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static let fileExtension = "auchain"

    private func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).\(Self.fileExtension)")
    }
}
