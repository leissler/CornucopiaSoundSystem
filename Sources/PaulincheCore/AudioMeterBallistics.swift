import Foundation

/// Shared level/peak timing for every Paulinche meter presentation. Consumers
/// render the returned bins; they must not apply independent attack, fall, or
/// peak-hold behavior in software or hardware adapters.
public struct AudioMeterBallistics: Sendable {
    public static let levelFallSecondsRange = 0.0...1.0
    public static let defaultLevelFallSeconds = 0.25

    /// Display position in the same logarithmic 0...1 space as the segmented
    /// meter, not linear audio amplitude. This makes the configured fall time
    /// independent of how loud the last peak happened to be.
    private var displayedLevels: [Double]
    private var fallRates: [Double]
    private var peakBins: [UInt8]
    private var peakHoldUntil: [Date]
    private var lastUpdate: Date?
    private let peakHoldSeconds: Double
    private let levelFallSeconds: Double

    public init(count: Int, peakHoldSeconds: Double, levelFallSeconds: Double) {
        displayedLevels = Array(repeating: 0, count: count)
        fallRates = Array(repeating: 0, count: count)
        peakBins = Array(repeating: 0, count: count)
        peakHoldUntil = Array(repeating: Date.distantPast, count: count)
        self.peakHoldSeconds = min(2, max(0, peakHoldSeconds.isFinite ? peakHoldSeconds : 0.35))
        self.levelFallSeconds = Self.clampedLevelFallSeconds(levelFallSeconds)
    }

    public static func clampedLevelFallSeconds(_ value: Double) -> Double {
        let finiteValue = value.isFinite ? value : defaultLevelFallSeconds
        return min(levelFallSecondsRange.upperBound, max(levelFallSecondsRange.lowerBound, finiteValue))
    }

    public mutating func displayedBins(
        for rawLevels: [Double],
        segmentCount: Int,
        at now: Date
    ) -> AudioMeterBins {
        ensureStorage(for: rawLevels.count)
        let elapsed = lastUpdate.map { max(0, now.timeIntervalSince($0)) } ?? 0
        lastUpdate = now

        for channel in rawLevels.indices {
            let rawLevel = AudioMeterScale.normalizedSegmentPosition(forAmplitude: rawLevels[channel])
            if levelFallSeconds == 0 {
                displayedLevels[channel] = rawLevel
                fallRates[channel] = 0
            } else if rawLevel > displayedLevels[channel] {
                displayedLevels[channel] = rawLevel
                // The complete currently visible distance reaches silence in
                // exactly levelFallSeconds, regardless of the peak amplitude.
                fallRates[channel] = rawLevel / levelFallSeconds
            } else {
                let fallAmount = elapsed * fallRates[channel]
                displayedLevels[channel] = max(rawLevel, displayedLevels[channel] - fallAmount)
            }
        }

        let levelBins = Self.bins(forNormalizedPositions: displayedLevels, segmentCount: segmentCount)
        for channel in levelBins.indices {
            let levelBin = levelBins[channel]
            if levelBin >= peakBins[channel] {
                peakBins[channel] = levelBin
                peakHoldUntil[channel] = now.addingTimeInterval(peakHoldSeconds)
            } else if peakHoldSeconds <= 0 || now >= peakHoldUntil[channel] {
                peakBins[channel] = levelBin
            }
        }

        return AudioMeterBins(levels: levelBins, peaks: peakBins)
    }

    private static func bins(forNormalizedPositions levels: [Double], segmentCount: Int) -> [UInt8] {
        let cappedSegmentCount = max(1, min(Int(UInt8.max), segmentCount))
        return levels.map { level in
            guard level > 0 else { return 0 }
            let scaled = level * Double(cappedSegmentCount)
            return UInt8(min(cappedSegmentCount, max(1, Int((scaled - 1e-9).rounded(.up)))))
        }
    }

    private mutating func ensureStorage(for count: Int) {
        guard displayedLevels.count != count || fallRates.count != count || peakBins.count != count || peakHoldUntil.count != count else { return }
        displayedLevels = Array(repeating: 0, count: count)
        fallRates = Array(repeating: 0, count: count)
        peakBins = Array(repeating: 0, count: count)
        peakHoldUntil = Array(repeating: Date.distantPast, count: count)
        lastUpdate = nil
    }
}

public struct AudioMeterBins: Equatable, Sendable {
    public var levels: [UInt8]
    public var peaks: [UInt8]

    public init(levels: [UInt8], peaks: [UInt8]) {
        self.levels = levels
        self.peaks = peaks
    }
}
