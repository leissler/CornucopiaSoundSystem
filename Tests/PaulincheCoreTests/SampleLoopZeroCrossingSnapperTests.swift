import XCTest
@testable import PaulincheCore

final class SampleLoopZeroCrossingSnapperTests: XCTestCase {
    func testSnapsToNearestZeroCrossingBoundary() {
        let frames: [Float] = [0.8, 0.4, 0.1, -0.2, -0.6]

        let snapped = SampleLoopZeroCrossingSnapper.snappedFrame(2, in: frames)

        XCTAssertEqual(snapped, 3)
    }

    func testRespectsAllowedRange() {
        let frames: [Float] = [0.8, 0.4, 0.1, -0.2, -0.6]

        let snapped = SampleLoopZeroCrossingSnapper.snappedFrame(2, in: frames, allowedRange: 0...2)

        XCTAssertEqual(snapped, 2)
    }

    func testFallsBackToQuietestNearbyBoundaryWithoutCrossing() {
        let frames: [Float] = [0.7, 0.3, 0.05, 0.2, 0.5]

        let snapped = SampleLoopZeroCrossingSnapper.snappedFrame(1, in: frames)

        XCTAssertEqual(snapped, 2)
    }
}
