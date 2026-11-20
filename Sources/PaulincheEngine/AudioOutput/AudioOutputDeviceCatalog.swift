import CoreAudio
import Foundation
import Observation

/// Live list of output devices and the system default. CoreAudio notifies on
/// hot-plug and default changes; the catalog refreshes on the main queue and
/// tells its owner.
@MainActor
@Observable
public final class AudioOutputDeviceCatalog {
    public private(set) var devices: [AudioOutputDevice] = []
    public private(set) var systemDefault: AudioOutputDevice?
    @ObservationIgnored public var onChange: (() -> Void)?
    @ObservationIgnored private var listeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []

    public init() {
        refresh()
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.refresh()
                    self?.onChange?()
                }
            }
            if AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block) == noErr {
                listeners.append((address, block))
            }
        }
    }

    isolated deinit {
        for (address, block) in listeners {
            var address = address
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        }
    }

    public func device(uid: String) -> AudioOutputDevice? {
        devices.first { $0.uid == uid }
    }

    private func refresh() {
        let all = CoreAudioOutputDevices.all()
        if all != devices { devices = all }
        let fallback = CoreAudioOutputDevices.defaultOutputDeviceID().flatMap(CoreAudioOutputDevices.device)
        if fallback != systemDefault { systemDefault = fallback }
    }
}
