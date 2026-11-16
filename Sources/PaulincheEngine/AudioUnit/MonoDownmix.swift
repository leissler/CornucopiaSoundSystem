import AVFoundation

/// Paula is mono, and so is every `SampleInstrument` in the model — AU output
/// (frequently stereo) gets folded down right after rendering, before it ever
/// becomes sample data.
enum MonoDownmix {
    /// Averages a (deinterleaved, `AVAudioFormat.standardFormat`) PCM buffer's
    /// channels down to a single `[Float]`.
    static func frames(from buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channelData = buffer.floatChannelData else { return [] }
        let frameCount = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        guard channelCount > 0, frameCount > 0 else { return [] }

        var result = [Float](repeating: 0, count: frameCount)
        for channel in 0..<channelCount {
            let channelPointer = channelData[channel]
            for frame in 0..<frameCount {
                result[frame] += channelPointer[frame]
            }
        }
        let scale = 1 / Float(channelCount)
        for frame in 0..<frameCount {
            result[frame] *= scale
        }
        return result
    }
}
