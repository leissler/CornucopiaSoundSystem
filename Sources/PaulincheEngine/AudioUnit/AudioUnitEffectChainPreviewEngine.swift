import AVFoundation
import Observation

/// Realtime preview for the effect-chain bake (story A): loops the target
/// sample through a live chain of `AudioUnitInstance`s so parameter tweaks
/// are heard immediately. Its own small, disposable `AVAudioEngine` — never
/// the realtime playback engine, matching every other preview path in the
/// app (`InstrumentAuditionEngine`, `ModuleSamplePreviewPlayer`).
///
/// Chain edits (add/remove/reorder/bypass) rebuild the graph outright rather
/// than patching it incrementally — simple, correct, and a brief glitch on
/// edit is an acceptable trade for the complexity a seamless rebuild would add.
@MainActor
@Observable
public final class AudioUnitEffectChainPreviewEngine {
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private let masterGainNode = PreviewMasterGainNode()
    @ObservationIgnored private var chainNodes: [AVAudioUnit] = []
    @ObservationIgnored private var sourceBuffer: AVAudioPCMBuffer?
    @ObservationIgnored private var isEngineRunning = false

    public private(set) var isPlaying = false

    public init() {
        engine.attach(player)
        engine.attach(masterGainNode.audioNode)
        AudioOutputSelection.shared.register(engine, owner: self)
    }

    public func setMasterGain(_ value: Double) {
        masterGainNode.setMasterGain(value)
    }

    /// Loads (mono) frames as the loop source for preview. Call before `play()`.
    public func setSource(frames: [Float], sampleRate: Double) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames.count)),
              let channelData = buffer.floatChannelData
        else {
            sourceBuffer = nil
            return
        }
        buffer.frameLength = AVAudioFrameCount(frames.count)
        frames.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            for channel in 0..<Int(format.channelCount) {
                channelData[channel].update(from: base, count: frames.count)
            }
        }
        sourceBuffer = buffer
    }

    /// Rebuilds the live graph for the given chain, in order. Bypassed slots
    /// are simply omitted by the caller — the engine only ever sees the
    /// active chain, never a bypass flag.
    public func setChain(_ instances: [AudioUnitInstance]) {
        let wasPlaying = isPlaying
        stop()

        for node in chainNodes {
            engine.disconnectNodeOutput(node)
            engine.detach(node)
        }
        engine.disconnectNodeOutput(player)
        engine.disconnectNodeOutput(masterGainNode.audioNode)

        chainNodes = instances.map(\.avAudioUnit)
        for node in chainNodes {
            engine.attach(node)
        }

        guard let format = sourceBuffer?.format
            ?? AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        else { return }

        var previous: AVAudioNode = player
        for node in chainNodes {
            engine.connect(previous, to: node, format: format)
            previous = node
        }
        engine.connect(previous, to: masterGainNode.audioNode, format: format)
        engine.connect(masterGainNode.audioNode, to: engine.mainMixerNode, format: format)

        if wasPlaying {
            play()
        }
    }

    public func play() {
        guard let sourceBuffer else { return }
        do {
            if !isEngineRunning {
                try engine.start()
                isEngineRunning = true
            }
        } catch {
            isPlaying = false
            return
        }
        player.scheduleBuffer(sourceBuffer, at: nil, options: .loops, completionHandler: nil)
        player.play()
        isPlaying = true
    }

    public func stop() {
        player.stop()
        isPlaying = false
    }

    public func teardown() {
        stop()
        if isEngineRunning {
            engine.stop()
            isEngineRunning = false
        }
    }
}
