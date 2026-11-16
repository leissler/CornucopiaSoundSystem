import AVFoundation
import Foundation

/// Final gain stage for disposable app preview graphs. It deliberately lives
/// after the preview's instrument/effect processing so Master Gain changes what
/// the user hears without changing the material that an offline bake produces.
@MainActor
public final class PreviewMasterGainNode {
    public let audioNode = AVAudioUnitEQ(numberOfBands: 0)
    public private(set) var masterGain: Double

    public init(masterGain: Double = RealtimePlaybackEngine.defaultMasterGain) {
        let clampedGain = RealtimePlaybackEngine.clampedMasterGain(masterGain)
        self.masterGain = clampedGain
        audioNode.globalGain = Self.decibels(for: clampedGain)
    }

    public func setMasterGain(_ value: Double) {
        let clampedGain = RealtimePlaybackEngine.clampedMasterGain(value)
        guard masterGain != clampedGain else { return }
        masterGain = clampedGain
        audioNode.globalGain = Self.decibels(for: clampedGain)
    }

    static func decibels(for gain: Double) -> Float {
        Float(20 * log10(RealtimePlaybackEngine.clampedMasterGain(gain)))
    }
}

/// Audio-thread-owned linear ramp used by source-node preview engines so a
/// settings-slider move cannot introduce a discontinuity in an active voice.
struct MasterGainRamp {
    private(set) var current: Float
    private(set) var target: Float
    private var step: Float = 0
    private var remainingFrames = 0

    init(_ value: Double) {
        let gain = Float(RealtimePlaybackEngine.clampedMasterGain(value))
        current = gain
        target = gain
    }

    mutating func setTarget(_ value: Double, sampleRate: Double, immediately: Bool) {
        target = Float(RealtimePlaybackEngine.clampedMasterGain(value))
        guard !immediately else {
            current = target
            step = 0
            remainingFrames = 0
            return
        }

        remainingFrames = max(1, Int(sampleRate * 0.01))
        step = (target - current) / Float(remainingFrames)
    }

    mutating func next() -> Float {
        guard remainingFrames > 0 else { return target }
        current += step
        remainingFrames -= 1
        if remainingFrames == 0 {
            current = target
        }
        return current
    }
}
