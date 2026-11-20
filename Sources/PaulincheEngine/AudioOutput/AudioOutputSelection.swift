import AVFoundation
import AudioToolbox
import CoreAudio
import Foundation

/// The one output device every app engine plays through. Engines register
/// once; a new selection re-routes all of them, and later registrations
/// start on the current selection before they first run.
public final class AudioOutputSelection: @unchecked Sendable {
    public static let shared = AudioOutputSelection()

    private struct Client {
        weak var owner: AnyObject?
        let route: (AudioDeviceID) -> Void
    }

    private let lock = NSLock()
    private var clients: [Client] = []
    private var deviceID: AudioDeviceID?

    public init() {}

    public var selectedDeviceID: AudioDeviceID? {
        lock.withLock { deviceID }
    }

    /// `route` must point the owner's output at the device; it runs now when a
    /// device is already selected, and on every later selection.
    public func register(owner: AnyObject, route: @escaping (AudioDeviceID) -> Void) {
        let current: AudioDeviceID? = lock.withLock {
            clients.removeAll { $0.owner == nil }
            clients.append(Client(owner: owner, route: route))
            return deviceID
        }
        if let current { route(current) }
    }

    public func register(_ engine: AVAudioEngine, owner: AnyObject) {
        register(owner: owner) { [weak engine] deviceID in
            guard let engine else { return }
            Self.route(engine, to: deviceID)
        }
    }

    public func select(_ newDeviceID: AudioDeviceID) {
        let routes: [(AudioDeviceID) -> Void] = lock.withLock {
            deviceID = newDeviceID
            clients.removeAll { $0.owner == nil }
            return clients.map(\.route)
        }
        routes.forEach { $0(newDeviceID) }
    }

    /// AVAudioEngine only accepts a new HAL device while stopped; a running
    /// engine is restarted on the new device.
    @discardableResult
    public static func route(_ engine: AVAudioEngine, to deviceID: AudioDeviceID) -> Bool {
        guard let unit = engine.outputNode.audioUnit else { return false }
        var current = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        if AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &current, &size) == noErr,
           current == deviceID {
            return true
        }
        let wasRunning = engine.isRunning
        if wasRunning { engine.stop() }
        var target = deviceID
        let status = AudioUnitSetProperty(
            unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
            &target, UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        if wasRunning { try? engine.start() }
        return status == noErr
    }
}
