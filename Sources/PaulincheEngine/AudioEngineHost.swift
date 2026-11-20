import AVFoundation
import CoreAudio
import Foundation

/// Owns the single always-hot `AVAudioEngine` that all persistent audio
/// clients (playback, audition, previews, metronome) share as source nodes on
/// its main mixer. One engine means one HAL IOProc, one device clock and one
/// configuration-change recovery path instead of one per client — separate
/// engines never were a fault boundary anyway, since every IOProc shares the
/// same device IO cycle.
///
/// Clients attach their source node once and leave it attached for the app's
/// lifetime; an idle node renders silence. Detaching is reserved for real
/// teardown (tests, deinit).
public final class AudioEngineHost: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var configurationChangeObserver: NSObjectProtocol?

    public init() {
        configurationChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            // Never restart synchronously from the notification thread — CoreAudio
            // may still hold internal locks while posting, which can deadlock
            // against a concurrent ensureRunning() on another thread.
            DispatchQueue.main.async {
                self?.prewarm()
            }
        }
        AudioOutputSelection.shared.register(owner: self) { [weak self] deviceID in
            self?.route(to: deviceID)
        }
    }

    private func route(to deviceID: AudioDeviceID) {
        lock.lock()
        defer { lock.unlock() }
        AudioOutputSelection.route(engine, to: deviceID)
    }

    deinit {
        if let configurationChangeObserver {
            NotificationCenter.default.removeObserver(configurationChangeObserver)
        }
        engine.stop()
    }

    public var isRunning: Bool {
        engine.isRunning
    }

    /// The engine stays hot across all client activity (idle source nodes
    /// render silence), so no user action ever pays the audio-hardware
    /// spin-up cost. Call once at app start to move that cost to launch.
    public func prewarm() {
        try? ensureRunning()
    }

    public func ensureRunning() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !engine.isRunning else { return }
        try engine.start()
    }

    public func attach(_ node: AVAudioSourceNode, format: AVAudioFormat) {
        lock.lock()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        lock.unlock()
    }

    /// Real teardown only — after this the node receives no further render
    /// callbacks, which is what client quiescence checks rely on.
    public func detach(_ node: AVAudioSourceNode) {
        lock.lock()
        engine.detach(node)
        lock.unlock()
    }
}
