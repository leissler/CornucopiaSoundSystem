import Foundation

/// The concrete single-cycle geometry shipped for a wavetable instrument on
/// OCS. Reducing the number of samples per cycle lowers Paula's required DMA
/// sample rate; multiplying the period by the inverse ratio keeps the musical
/// oscillator pitch unchanged.
public struct OCSWavetableExportLayout: Codable, Equatable, Sendable {
    /// `Note.amigaPeriod` is anchored to Paulinche's original 64-sample
    /// wavetable cycle. Other target frame sizes must compensate relative to
    /// that reference, not merely relative to their document frame size.
    public static let periodReferenceFrameSize = 64

    /// The player reads frame offsets as unsigned words; $ffff is reserved
    /// for "keep the macro frame" in song-bank tables.
    public static let maximumFrameByteOffset = 0xfffe

    public var sourceFrameSize: Int
    public var targetFrameSize: Int
    /// Byte offset of every bank frame when the bank ships one shared window
    /// source instead of contiguous frame copies. Nil means copies.
    public var frameOffsets: [Int]?

    public init(sourceFrameSize: Int, targetFrameSize: Int, frameOffsets: [Int]? = nil) {
        let source = max(2, sourceFrameSize) & ~1
        let target = min(source, max(2, targetFrameSize) & ~1)
        self.sourceFrameSize = source
        self.targetFrameSize = target
        self.frameOffsets = frameOffsets.flatMap { $0.isEmpty ? nil : $0.map { max(0, $0) & ~1 } }
    }

    public var periodScale: Double {
        Double(Self.periodReferenceFrameSize) / Double(targetFrameSize)
    }

    public func frameByteOffset(_ frameIndex: Int) -> Int {
        guard let frameOffsets else { return max(0, frameIndex) * targetFrameSize }
        return frameOffsets[min(frameOffsets.count - 1, max(0, frameIndex))]
    }

    public func maximumFrameByteOffset(frameCount: Int) -> Int {
        frameOffsets?.max() ?? max(0, frameCount - 1) * targetFrameSize
    }
}

/// Target-only wavetable conditioning. It never mutates the document's
/// instrument; the reduced bank is a compiled representation carried by the
/// OCS package.
public enum OCSWavetableAdapter {
    public static func layout(
        for wavetable: WavetableInstrument,
        maximumEffectiveSampleRate: Double?,
        profile: TargetProfile
    ) -> OCSWavetableExportLayout {
        let sourceFrameSize = max(2, wavetable.frameSize) & ~1
        var targetFrameSize = sourceFrameSize
        if let maximumEffectiveSampleRate,
           maximumEffectiveSampleRate.isFinite,
           maximumEffectiveSampleRate > profile.safeMaxSampleRate
        {
            var targetRate = maximumEffectiveSampleRate
            while targetRate > profile.safeMaxSampleRate, targetFrameSize > 16 {
                let nextFrameSize = max(16, (targetFrameSize / 2) & ~1)
                guard nextFrameSize < targetFrameSize else { break }
                targetRate *= Double(nextFrameSize) / Double(targetFrameSize)
                targetFrameSize = nextFrameSize
            }
        }
        return OCSWavetableExportLayout(
            sourceFrameSize: sourceFrameSize,
            targetFrameSize: targetFrameSize,
            frameOffsets: sharedWindowOffsets(for: wavetable, targetFrameSize: targetFrameSize)
        )
    }

    /// Overlapping windows share one source span on the target; windows
    /// that sit apart are cheaper as copies, so they keep the plain layout.
    private static func sharedWindowOffsets(for wavetable: WavetableInstrument, targetFrameSize: Int) -> [Int]? {
        // Without a macro the player only ever plays the bank's first bytes.
        guard WavetableMacroCompiler.hasChipModulation(wavetable),
              let bank = wavetable.windowBank,
              let span = sourceSpan(of: bank, windowLength: wavetable.frameSize)
        else { return nil }
        let ratio = Double(targetFrameSize) / Double(max(2, wavetable.frameSize))
        let sharedBytes = targetSpanLength(span.count, ratio: ratio, targetFrameSize: targetFrameSize)
        guard sharedBytes < bank.frameOffsets.count * targetFrameSize else { return nil }
        return bank.frameOffsets.map { Int(Double($0 - span.lowerBound) * ratio) & ~1 }
    }

    private static func sourceSpan(of bank: WavetableWindowBank, windowLength: Int) -> Range<Int>? {
        guard let first = bank.frameOffsets.min(), let last = bank.frameOffsets.max() else { return nil }
        return first..<min(bank.source.count, last + windowLength)
    }

    private static func targetSpanLength(_ sourceCount: Int, ratio: Double, targetFrameSize: Int) -> Int {
        max(targetFrameSize, Int((Double(sourceCount) * ratio).rounded(.up)) + 1) & ~1
    }

    /// The bank bytes the target plays: the shared window span, resampled
    /// with the frame-size ratio, or the contiguous adapted frames.
    public static func bankFrames(
        _ wavetable: WavetableInstrument,
        layout: OCSWavetableExportLayout
    ) -> [Float] {
        guard layout.frameOffsets != nil,
              let bank = wavetable.windowBank,
              let span = sourceSpan(of: bank, windowLength: wavetable.frameSize)
        else { return adapted(wavetable, layout: layout).frames }
        let source = Array(bank.source[span])
        let ratio = Double(layout.targetFrameSize) / Double(max(2, wavetable.frameSize))
        let count = targetSpanLength(source.count, ratio: ratio, targetFrameSize: layout.targetFrameSize)
        guard ratio != 1 else { return source + Array(repeating: 0, count: max(0, count - source.count)) }
        return (0..<count).map { index in
            let position = Double(index) / ratio
            let lower = min(source.count - 1, Int(position))
            let upper = min(source.count - 1, lower + 1)
            let fraction = Float(position - Double(lower))
            return source[lower] + (source[upper] - source[lower]) * fraction
        }
    }

    public static func adaptedMaximumEffectiveSampleRate(
        _ maximumEffectiveSampleRate: Double?,
        layout: OCSWavetableExportLayout
    ) -> Double? {
        maximumEffectiveSampleRate.map {
            $0 * Double(layout.targetFrameSize) / Double(layout.sourceFrameSize)
        }
    }

    public static func adapted(
        _ wavetable: WavetableInstrument,
        layout: OCSWavetableExportLayout
    ) -> WavetableInstrument {
        guard layout.targetFrameSize != layout.sourceFrameSize else {
            return wavetable
        }

        let sourceFrameSize = max(1, wavetable.frameSize)
        let frameCount = max(
            1,
            min(wavetable.frameCount, wavetable.frames.count / sourceFrameSize)
        )
        var frames: [Float] = []
        frames.reserveCapacity(frameCount * layout.targetFrameSize)
        for frameIndex in 0..<frameCount {
            let start = frameIndex * sourceFrameSize
            let sourceFrame = Array(wavetable.frames[start..<(start + sourceFrameSize)])
            frames.append(contentsOf: cyclicallyResampled(
                sourceFrame,
                targetCount: layout.targetFrameSize
            ))
        }

        var adapted = wavetable
        adapted.frameCount = frameCount
        adapted.frameSize = layout.targetFrameSize
        adapted.frames = frames
        return adapted
    }

    private static func cyclicallyResampled(
        _ source: [Float],
        targetCount: Int
    ) -> [Float] {
        guard !source.isEmpty, targetCount > 0 else { return source }
        guard source.count != targetCount else { return source }
        guard source.count > 1 else {
            return Array(repeating: source[0], count: targetCount)
        }

        let scale = Double(source.count) / Double(targetCount)
        return (0..<targetCount).map { targetIndex in
            let sourcePosition = Double(targetIndex) * scale
            let lower = Int(sourcePosition.rounded(.down)) % source.count
            let upper = (lower + 1) % source.count
            let fraction = Float(sourcePosition - Double(Int(sourcePosition.rounded(.down))))
            return source[lower] + ((source[upper] - source[lower]) * fraction)
        }
    }
}
