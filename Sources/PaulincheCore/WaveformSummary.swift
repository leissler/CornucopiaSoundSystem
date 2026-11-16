import Foundation

/// A compact, precomputed rendering summary for a sample's waveform: a
/// downsampled min/max envelope plus the peak amplitude.
///
/// Drawing a waveform means, per screen column, the min and max of the samples
/// under it, and a normalization gain from the overall peak. Doing that against
/// the raw frames is O(sampleLength) *per draw* — pathological for long samples
/// that repaint on every playhead tick or scroll. This type carries the reduction
/// once (built off the raw frames when the sample is created or loaded), so the
/// view renders from at most `columnCount` buckets regardless of sample length.
public struct WaveformSummary: Codable, Equatable, Sendable {
    /// Envelope resolution. Wide enough for a full-window editor display; the
    /// renderer buckets further down to the actual pixel width.
    public static let columnCount = 2_048

    /// Source frame count, used to detect a stale summary on decode.
    public var frameCount: Int
    /// Largest absolute amplitude across all frames (drives the display gain).
    public var peak: Float
    /// Per-column minimum, length `min(columnCount, frameCount)`.
    public var minima: [Float]
    /// Per-column maximum, paired with `minima`.
    public var maxima: [Float]

    public init(frames: [Float], columnCount: Int = WaveformSummary.columnCount) {
        let count = frames.count
        frameCount = count

        guard count > 0, columnCount > 0 else {
            peak = 0
            minima = []
            maxima = []
            return
        }

        let columns = min(columnCount, count)
        var minima = [Float](repeating: 0, count: columns)
        var maxima = [Float](repeating: 0, count: columns)
        var peak: Float = 0

        frames.withUnsafeBufferPointer { buffer in
            for column in 0..<columns {
                let start = column * count / columns
                let end = max(start + 1, (column + 1) * count / columns)
                var low = buffer[start]
                var high = buffer[start]
                var index = start
                while index < end {
                    let value = buffer[index]
                    if value < low { low = value }
                    if value > high { high = value }
                    let magnitude = abs(value)
                    if magnitude > peak { peak = magnitude }
                    index += 1
                }
                minima[column] = low
                maxima[column] = high
            }
        }

        self.peak = peak
        self.minima = minima
        self.maxima = maxima
    }

    public var isEmpty: Bool { maxima.isEmpty }

    /// A summary restricted to a frame range, cut from the existing columns
    /// instead of re-reducing the raw PCM — O(columnCount) rather than
    /// O(frames), so callers may derive it inside a view body. Column
    /// granularity limits precision to frameCount/columnCount frames, which
    /// is below one pixel for any on-screen strip.
    public func slice(frameRange: Range<Int>) -> WaveformSummary {
        let clamped = max(0, frameRange.lowerBound)..<min(frameCount, frameRange.upperBound)
        guard frameCount > 0, !isEmpty, !clamped.isEmpty else { return WaveformSummary(frames: []) }
        guard clamped != 0..<frameCount else { return self }

        let columns = maxima.count
        let lower = min(columns - 1, clamped.lowerBound * columns / frameCount)
        let upper = max(lower + 1, min(columns, clamped.upperBound * columns / frameCount))

        var sliced = self
        sliced.frameCount = clamped.count
        sliced.minima = Array(minima[lower..<upper])
        sliced.maxima = Array(maxima[lower..<upper])
        sliced.peak = zip(sliced.minima, sliced.maxima)
            .map { max(abs($0), abs($1)) }
            .max() ?? 0
        return sliced
    }

    /// Normalization gain matching the previous per-draw computation: quiet
    /// samples are boosted toward a 0.72 reference, loud ones left untouched.
    public var displayGain: Double {
        guard peak > 0, peak < 0.72 else { return 1 }
        return min(6, 0.72 / Double(peak))
    }
}
