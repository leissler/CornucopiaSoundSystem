import Foundation
import Observation
import PaulincheEngine

/// The user's output-device choice: a device by UID, or the system default.
/// A chosen device that is unplugged falls back to the system default and
/// comes back when it reappears.
@MainActor
@Observable
final class AudioOutputController {
    let catalog = AudioOutputDeviceCatalog()
    private(set) var preferredUID: String?
    private(set) var preferredName: String?

    @ObservationIgnored private let defaults: UserDefaults
    private static let uidKey = "PaulincheAudioOutputDeviceUID"
    private static let nameKey = "PaulincheAudioOutputDeviceName"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferredUID = defaults.string(forKey: Self.uidKey)
        preferredName = defaults.string(forKey: Self.nameKey)
        catalog.onChange = { [weak self] in self?.apply() }
        apply()
    }

    var activeDevice: AudioOutputDevice? {
        preferredUID.flatMap(catalog.device(uid:)) ?? catalog.systemDefault
    }

    var isPreferredDeviceMissing: Bool {
        preferredUID.map { catalog.device(uid: $0) == nil } ?? false
    }

    func select(uid: String?) {
        preferredUID = uid
        preferredName = uid.flatMap(catalog.device(uid:))?.name
        if let uid {
            defaults.set(uid, forKey: Self.uidKey)
            defaults.set(preferredName, forKey: Self.nameKey)
        } else {
            defaults.removeObject(forKey: Self.uidKey)
            defaults.removeObject(forKey: Self.nameKey)
        }
        apply()
    }

    private func apply() {
        guard let deviceID = activeDevice?.deviceID else { return }
        AudioOutputSelection.shared.select(deviceID)
    }
}
