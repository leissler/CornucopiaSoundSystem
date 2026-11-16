import AudioToolbox
import AVFoundation

/// The result of an offline AU bake: raw frames plus the rate they were
/// rendered at. Mono — see `MonoDownmix`.
public struct AudioUnitBakeResult: Sendable {
    public let frames: [Float]
    public let sampleRate: Double
}

/// Offline (non-realtime) AudioUnit rendering — the actual "bake" behind both
/// user stories. Each call builds a fresh, disposable `AVAudioEngine` in
/// `.offline` manual rendering mode; nothing here ever touches a live-preview
/// engine or the realtime playback engine.
///
/// Tail rendering: once the scheduled input (the sample, or the note's hold
/// duration) is exhausted, rendering continues — capturing reverb/delay tails
/// or a synth's release phase — until several consecutive chunks fall below a
/// silence floor, or a safety cap is hit. This is what makes the bake
/// destructive-but-complete: no premature cutoffs.
public enum AudioUnitOfflineRenderer {
    private static let chunkFrameCount: AVAudioFrameCount = 1_024
    /// ~ -62 dBFS peak — quiet enough to call "tail is over" without cutting
    /// off a genuinely slow decay.
    private static let silenceThreshold: Float = 0.0008
    private static let silenceTailChunksRequired = 12
    private static let maxTailSeconds: Double = 6
    private static let maxTotalSeconds: Double = 60

    /// Renders `frames` (mono, at `sampleRate`) through `chain`, in order.
    /// `chain` must already carry the state the caller wants baked (see
    /// `AudioUnitInstance.copyState(to:)`) and must not be attached to any
    /// other engine.
    public static func renderEffectChain(
        frames: [Float],
        sampleRate: Double,
        chain: [AudioUnitInstance]
    ) async throws -> AudioUnitBakeResult {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw AudioUnitHostError.unsupportedFormat
        }
        guard let sourceBuffer = stereoBuffer(monoFrames: frames, format: format) else {
            throw AudioUnitHostError.unsupportedFormat
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        for instance in chain {
            engine.attach(instance.avAudioUnit)
        }

        var previous: AVAudioNode = player
        for instance in chain {
            engine.connect(previous, to: instance.avAudioUnit, format: format)
            previous = instance.avAudioUnit
        }
        engine.connect(previous, to: engine.mainMixerNode, format: format)

        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: chunkFrameCount)
        // Explicit `completionHandler: nil` pins this to the synchronous,
        // fire-and-forget overload — the completion-callback-type overload is
        // `async` and only resumes once the scheduled audio has actually been
        // rendered, which would deadlock here (nothing pulls render blocks
        // until the loop below runs).
        player.scheduleBuffer(sourceBuffer, at: nil, options: [], completionHandler: nil)
        try engine.start()
        player.play()

        let rendered = try render(engine: engine, format: format, minimumFrames: Int(sourceBuffer.frameLength))
        engine.stop()

        return AudioUnitBakeResult(frames: MonoDownmix.frames(from: rendered), sampleRate: sampleRate)
    }

    /// Renders one note through `instrument`, optionally followed by
    /// `effects` in order (instrument → chain → mixer): note-on immediately,
    /// note-off after `holdSeconds`, then the tail — the instrument's own
    /// release *and* anything the chain adds on top (a reverb ringing past
    /// the note, say), captured by the same silence-detection loop either
    /// way. `instrument` and `effects` must already carry the state the
    /// caller wants baked and must not be attached to any other engine.
    public static func renderInstrumentNote(
        instrument: AudioUnitInstance,
        effects: [AudioUnitInstance] = [],
        pitch: UInt8,
        velocity: UInt8,
        holdSeconds: Double,
        sampleRate: Double
    ) async throws -> AudioUnitBakeResult {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw AudioUnitHostError.unsupportedFormat
        }

        let engine = AVAudioEngine()
        engine.attach(instrument.avAudioUnit)
        for effect in effects {
            engine.attach(effect.avAudioUnit)
        }

        var previous: AVAudioNode = instrument.avAudioUnit
        for effect in effects {
            engine.connect(previous, to: effect.avAudioUnit, format: format)
            previous = effect.avAudioUnit
        }
        engine.connect(previous, to: engine.mainMixerNode, format: format)

        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: chunkFrameCount)
        try engine.start()

        instrument.startNote(pitch: pitch, velocity: velocity)
        let holdFrames = Int(holdSeconds * sampleRate)
        let rendered = try render(engine: engine, format: format, minimumFrames: holdFrames) {
            instrument.stopNote(pitch: pitch)
        }
        engine.stop()

        return AudioUnitBakeResult(frames: MonoDownmix.frames(from: rendered), sampleRate: sampleRate)
    }

    // MARK: Shared render loop

    /// Pulls render chunks until `minimumFrames` worth of audio has been
    /// captured *and* the tail has decayed into silence (or the safety caps
    /// trip). `onMinimumFramesReached` fires once, right as the minimum is
    /// crossed — the hook effects/instruments use to stop scheduling new
    /// input (nothing for effects; note-off for instruments).
    private static func render(
        engine: AVAudioEngine,
        format: AVAudioFormat,
        minimumFrames: Int,
        onMinimumFramesReached: (() -> Void)? = nil
    ) throws -> AVAudioPCMBuffer {
        let maxTotalFrames = Int(maxTotalSeconds * format.sampleRate)
        let maxTailFrames = Int(maxTailSeconds * format.sampleRate)
        // Headroom beyond maxTotalFrames so the final chunk that pushes past
        // the cap never overflows the accumulation buffer.
        guard let accumulated = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(maxTotalFrames) + chunkFrameCount
        ) else {
            throw AudioUnitHostError.renderFailed
        }
        accumulated.frameLength = 0

        var framesRendered = 0
        var didSignalMinimum = false
        var silentChunkCount = 0
        var tailFramesRendered = 0

        while framesRendered < maxTotalFrames {
            if !didSignalMinimum, framesRendered >= minimumFrames {
                didSignalMinimum = true
                onMinimumFramesReached?()
            }

            guard let chunk = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrameCount) else {
                throw AudioUnitHostError.renderFailed
            }
            let status = try engine.renderOffline(chunkFrameCount, to: chunk)
            switch status {
                case .success, .insufficientDataFromInputNode:
                    break
                case .cannotDoInCurrentContext:
                    continue
                case .error:
                    throw AudioUnitHostError.renderFailed
                @unknown default:
                    throw AudioUnitHostError.renderFailed
            }

            append(chunk, to: accumulated)
            framesRendered += Int(chunk.frameLength)

            if didSignalMinimum {
                tailFramesRendered += Int(chunk.frameLength)
                if peak(of: chunk) < silenceThreshold {
                    silentChunkCount += 1
                } else {
                    silentChunkCount = 0
                }
                if silentChunkCount >= silenceTailChunksRequired || tailFramesRendered >= maxTailFrames {
                    return accumulated
                }
            }
        }

        return accumulated
    }

    private static func append(_ chunk: AVAudioPCMBuffer, to accumulated: AVAudioPCMBuffer) {
        guard let destination = accumulated.floatChannelData, let source = chunk.floatChannelData else { return }
        let channelCount = Int(accumulated.format.channelCount)
        let destinationOffset = Int(accumulated.frameLength)
        let framesToCopy = Int(chunk.frameLength)
        for channel in 0..<channelCount {
            (destination[channel] + destinationOffset).update(from: source[channel], count: framesToCopy)
        }
        accumulated.frameLength += chunk.frameLength
    }

    private static func peak(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let channelCount = Int(buffer.format.channelCount)
        let frameCount = Int(buffer.frameLength)
        var peak: Float = 0
        for channel in 0..<channelCount {
            let pointer = channelData[channel]
            for frame in 0..<frameCount {
                peak = max(peak, abs(pointer[frame]))
            }
        }
        return peak
    }

    private static func stereoBuffer(monoFrames: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(monoFrames.count)),
              let channelData = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(monoFrames.count)
        monoFrames.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            for channel in 0..<Int(format.channelCount) {
                channelData[channel].update(from: base, count: monoFrames.count)
            }
        }
        return buffer
    }
}
