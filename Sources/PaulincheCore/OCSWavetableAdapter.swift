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

    public var sourceFrameSize: Int
    public var targetFrameSize: Int

    public init(sourceFrameSize: Int, targetFrameSize: Int) {
        let source = max(2, sourceFrameSize) & ~1
        let target = min(source, max(2, targetFrameSize) & ~1)
        self.sourceFrameSize = source
        self.targetFrameSize = target
    }

    public var periodScale: Double {
        Double(Self.periodReferenceFrameSize) / Double(targetFrameSize)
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
        guard let maximumEffectiveSampleRate,
              maximumEffectiveSampleRate.isFinite,
              maximumEffectiveSampleRate > profile.safeMaxSampleRate
        else {
            return OCSWavetableExportLayout(
                sourceFrameSize: sourceFrameSize,
                targetFrameSize: sourceFrameSize
            )
        }

        var targetFrameSize = sourceFrameSize
        var targetRate = maximumEffectiveSampleRate
        while targetRate > profile.safeMaxSampleRate, targetFrameSize > 16 {
            let nextFrameSize = max(16, (targetFrameSize / 2) & ~1)
            guard nextFrameSize < targetFrameSize else { break }
            targetRate *= Double(nextFrameSize) / Double(targetFrameSize)
            targetFrameSize = nextFrameSize
        }
        return OCSWavetableExportLayout(
            sourceFrameSize: sourceFrameSize,
            targetFrameSize: targetFrameSize
        )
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
