public enum SampleLoopZeroCrossingSnapper {
    public static func snappedFrame(
        _ frame: Int,
        in frames: [Float],
        allowedRange: ClosedRange<Int>? = nil
    ) -> Int {
        guard !frames.isEmpty else { return 0 }
        let fullRange = 0...frames.count
        let range = allowedRange.map { clampedRange($0, to: fullRange) } ?? fullRange
        let target = min(max(range.lowerBound, frame), range.upperBound)
        let radius = searchRadius(frameCount: frames.count)
        let searchStart = max(range.lowerBound, target - radius)
        let searchEnd = min(range.upperBound, target + radius)

        var bestFrame = target
        var bestScore = zeroBoundaryScore(at: target, in: frames)
        var bestDistance = 0

        for candidate in searchStart...searchEnd {
            let score = zeroBoundaryScore(at: candidate, in: frames)
            let distance = abs(candidate - target)
            if score < bestScore || (score == bestScore && distance < bestDistance) {
                bestFrame = candidate
                bestScore = score
                bestDistance = distance
            }
        }

        return bestFrame
    }

    private static func searchRadius(frameCount: Int) -> Int {
        min(2_048, max(64, frameCount / 200))
    }

    private static func zeroBoundaryScore(at frame: Int, in frames: [Float]) -> Float {
        if frame <= 0 {
            return abs(frames[0])
        }
        if frame >= frames.count {
            return abs(frames[frames.count - 1])
        }

        let left = frames[frame - 1]
        let right = frames[frame]
        if left == 0 || right == 0 || (left < 0 && right > 0) || (left > 0 && right < 0) {
            return 0
        }
        return min(abs(left), abs(right))
    }

    private static func clampedRange(_ range: ClosedRange<Int>, to bounds: ClosedRange<Int>) -> ClosedRange<Int> {
        let lower = min(max(bounds.lowerBound, range.lowerBound), bounds.upperBound)
        let upper = min(max(lower, range.upperBound), bounds.upperBound)
        return lower...upper
    }
}
