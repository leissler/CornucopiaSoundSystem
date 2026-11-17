import AVFoundation
import Foundation

public final class MetronomeClickEngine: @unchecked Sendable {
    private let host: AudioEngineHost
    private let lock = NSLock()
    private let setupLock = NSLock()
    private var sourceNode: AVAudioSourceNode?
    private var sampleRate: Double
    /// nil while stopped — the always-attached source node then renders
    /// silence, keeping the shared engine's lifecycle out of the transport
    /// path. A count-in's first click must never pay an engine cold start.
    private var clickRenderer: MetronomeClickRenderer?

    public var isRunning: Bool {
        lock.lock()
        let value = clickRenderer != nil
        lock.unlock()
        return value
    }

    /// Without an explicit host the engine creates a private one, preserving
    /// the standalone behavior tests rely on; the app passes the shared host
    /// so all persistent audio clients run on a single AVAudioEngine.
    public init(sampleRate: Double = 44_100, host: AudioEngineHost? = nil) {
        self.sampleRate = sampleRate
        self.host = host ?? AudioEngineHost()
    }

    public func prewarm(startHost: Bool = true) {
        try? prepareIfNeeded(startHost: startHost)
    }

    /// `phaseSeconds` is the musical time already elapsed on the caller's beat
    /// grid (e.g. since pattern start). Seeding the frame counter with it makes
    /// a metronome enabled mid-playback click on the running grid — with the
    /// correct accent position — instead of restarting at beat one.
    public func start(tempo: Int, phaseSeconds: Double = 0) throws {
        try prepareIfNeeded()
        lock.lock()
        clickRenderer = MetronomeClickRenderer(
            sampleRate: sampleRate,
            tempo: tempo,
            phaseSeconds: phaseSeconds
        )
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        clickRenderer = nil
        lock.unlock()
    }

    private func prepareIfNeeded(startHost: Bool = true) throws {
        // Serialized against itself: the launch prewarm runs on a detached
        // task while an early Play calls start() from main — the former
        // check-then-attach dance could attach two source nodes, whose
        // callbacks would then both consume the shared click renderer.
        setupLock.lock()
        defer { setupLock.unlock() }
        if sourceNode == nil {
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
            let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
                let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard self.lock.try() else {
                    for buffer in buffers {
                        guard let data = buffer.mData else { continue }
                        memset(data, 0, Int(buffer.mDataByteSize))
                    }
                    return noErr
                }
                guard self.clickRenderer != nil else {
                    self.lock.unlock()
                    for buffer in buffers {
                        guard let data = buffer.mData else { continue }
                        memset(data, 0, Int(buffer.mDataByteSize))
                    }
                    return noErr
                }
                for frame in 0..<Int(frameCount) {
                    let sample = self.clickRenderer?.nextSample() ?? 0
                    // Fan the mono click out to every channel, handling both non-interleaved
                    // and interleaved (macOS 26) buffer layouts.
                    for buffer in buffers {
                        guard let data = buffer.mData else { continue }
                        let channels = max(1, Int(buffer.mNumberChannels))
                        let out = data.assumingMemoryBound(to: Float.self)
                        for channel in 0..<channels {
                            out[frame * channels + channel] = sample
                        }
                    }
                }
                self.lock.unlock()
                return noErr
            }
            lock.lock()
            sourceNode = node
            lock.unlock()
            host.attach(node, format: format)
        }
        if startHost {
            try host.ensureRunning()
        }
    }

}
