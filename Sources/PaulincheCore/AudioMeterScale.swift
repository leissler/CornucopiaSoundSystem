import Foundation

/// Shared dBFS conversion for human-readable sample peaks and segmented meters.
public enum AudioMeterScale {
    public static let defaultFloorDecibels = -60.0

    /// Input positions for the tapered meter response. With the default floor
    /// these correspond to -60, -48, -36, -24, -18, -12, -9, -6, -4, -3,
    /// -2, -1, and 0 dBFS. The quieter range stays logarithmic, while the top
    /// 12 dB receive seven of the twelve visible steps so loud samples still
    /// leave useful headroom and movement.
    private static let meterResponseAnchors = [
        0.0, 0.2, 0.4, 0.6, 0.7, 0.8, 0.85,
        0.9, 14.0 / 15.0, 0.95, 29.0 / 30.0, 59.0 / 60.0, 1.0,
    ]

    /// Converts a linear full-scale amplitude to dBFS. Silence and invalid
    /// values have no finite dBFS representation.
    public static func decibelsFullScale(forAmplitude amplitude: Double) -> Double? {
        guard amplitude.isFinite else { return nil }
        let magnitude = abs(amplitude)
        guard magnitude > 0 else { return nil }
        return min(0, 20 * log10(magnitude))
    }

    /// Maps a linear amplitude onto the tapered dBFS meter response. The first
    /// segment starts at the floor and the last one reaches 0 dBFS.
    public static func segmentBin(
        forAmplitude amplitude: Double,
        segmentCount: Int,
        floorDecibels: Double = defaultFloorDecibels
    ) -> Int {
        let segmentCount = max(1, segmentCount)
        let normalized = normalizedSegmentPosition(
            forAmplitude: amplitude,
            floorDecibels: floorDecibels
        )
        guard normalized > 0 else {
            return 0
        }
        return min(segmentCount, max(1, Int((normalized * Double(segmentCount)).rounded(.up))))
    }

    /// Continuous 0...1 position on the tapered logarithmic meter scale.
    /// Keeping ballistics in this space makes visible fall time independent of
    /// the source peak's linear amplitude.
    public static func normalizedSegmentPosition(
        forAmplitude amplitude: Double,
        floorDecibels: Double = defaultFloorDecibels
    ) -> Double {
        let floorDecibels = min(-1, floorDecibels.isFinite ? floorDecibels : defaultFloorDecibels)
        guard let decibels = decibelsFullScale(forAmplitude: amplitude), decibels >= floorDecibels else {
            return 0
        }
        let linearDecibelPosition = min(1, max(0, (decibels - floorDecibels) / -floorDecibels))
        let normalized = taperedPosition(forLinearDecibelPosition: linearDecibelPosition)
        // Reserve exact zero for silence/below-floor input while preserving the
        // long-standing contract that a signal exactly at the floor lights the
        // first segment.
        return normalized > 0 ? normalized : Double.leastNonzeroMagnitude
    }

    private static func taperedPosition(forLinearDecibelPosition position: Double) -> Double {
        guard position > 0 else { return 0 }
        guard position < 1 else { return 1 }

        for index in 0..<(meterResponseAnchors.count - 1) {
            let lower = meterResponseAnchors[index]
            let upper = meterResponseAnchors[index + 1]
            guard position <= upper else { continue }
            let intervalPosition = (position - lower) / (upper - lower)
            return (Double(index) + intervalPosition) / Double(meterResponseAnchors.count - 1)
        }
        return 1
    }
}
