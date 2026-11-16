import XCTest
@testable import PaulincheCore

final class AudioMeterBallisticsTests: XCTestCase {
    func testFallTimeControlsTheSharedLevelRelease() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var fast = AudioMeterBallistics(count: 1, peakHoldSeconds: 0, levelFallSeconds: 0.1)
        var slow = AudioMeterBallistics(count: 1, peakHoldSeconds: 0, levelFallSeconds: 1.0)

        _ = fast.displayedBins(for: [1], segmentCount: 100, at: start)
        _ = slow.displayedBins(for: [1], segmentCount: 100, at: start)
        let fastRelease = fast.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(0.05))
        let slowRelease = slow.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(0.05))

        XCTAssertEqual(fastRelease.levels, [50])
        XCTAssertEqual(slowRelease.levels, [95])
        XCTAssertLessThan(fastRelease.levels[0], slowRelease.levels[0])
    }

    func testFallDurationDoesNotShrinkForQuietPeaks() {
        let start = Date(timeIntervalSinceReferenceDate: 1_500)
        let minusThirtyDecibels = pow(10, -30.0 / 20.0)
        var ballistics = AudioMeterBallistics(count: 1, peakHoldSeconds: 0, levelFallSeconds: 1.0)

        XCTAssertEqual(
            ballistics.displayedBins(for: [minusThirtyDecibels], segmentCount: 100, at: start).levels,
            [21]
        )
        XCTAssertEqual(
            ballistics.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(0.5)).levels,
            [11]
        )
        XCTAssertEqual(
            ballistics.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(1.0)).levels,
            [0]
        )
    }

    func testAttackIsImmediateAndPeakHoldUsesTheSameTimeline() {
        let start = Date(timeIntervalSinceReferenceDate: 2_000)
        var ballistics = AudioMeterBallistics(count: 1, peakHoldSeconds: 0.2, levelFallSeconds: 1.0)

        let attack = ballistics.displayedBins(for: [1], segmentCount: 100, at: start)
        let held = ballistics.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(0.1))
        let released = ballistics.displayedBins(for: [0], segmentCount: 100, at: start.addingTimeInterval(0.21))

        XCTAssertEqual(attack.levels, [100])
        XCTAssertEqual(attack.peaks, [100])
        XCTAssertEqual(held.peaks, [100])
        XCTAssertLessThan(released.peaks[0], held.peaks[0])
    }

    func testFallSettingClampsToSupportedRange() {
        XCTAssertEqual(AudioMeterBallistics.clampedLevelFallSeconds(-1), 0)
        XCTAssertEqual(AudioMeterBallistics.clampedLevelFallSeconds(3), 1.0)
        XCTAssertEqual(
            AudioMeterBallistics.clampedLevelFallSeconds(.nan),
            AudioMeterBallistics.defaultLevelFallSeconds
        )
    }

    func testZeroFallTimeTracksTheNextRawSampleWithoutReleaseTail() {
        let start = Date(timeIntervalSinceReferenceDate: 3_000)
        var ballistics = AudioMeterBallistics(count: 1, peakHoldSeconds: 0, levelFallSeconds: 0)

        XCTAssertEqual(
            ballistics.displayedBins(for: [1], segmentCount: 12, at: start).levels,
            [12]
        )
        XCTAssertEqual(
            ballistics.displayedBins(for: [0], segmentCount: 12, at: start.addingTimeInterval(0.001)).levels,
            [0]
        )
    }
}
