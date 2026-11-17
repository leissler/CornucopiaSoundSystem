import Accelerate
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
        let length = vDSP_Length(frameCount)
        result.withUnsafeMutableBufferPointer { dstBuffer in
            guard let dst = dstBuffer.baseAddress else { return }
            for channel in 0..<channelCount {
                vDSP_vadd(dst, 1, channelData[channel], 1, dst, 1, length)
            }
            var scale = 1 / Float(channelCount)
            vDSP_vsmul(dst, 1, &scale, dst, 1, length)
        }
        return result
    }
}
