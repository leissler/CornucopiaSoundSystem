import XCTest
@testable import PaulincheControl

final class ControlSurfaceMeterFrameTests: XCTestCase {
    func testMeterFrameNormalizesTelemetryAndPhase() {
        let frame = ControlSurfaceMeterFrame(
            style: .auroraStrip,
            levels: [-1, 0.5, 2, .nan],
            peaks: [.infinity, 0.75],
            phase: 2.25
        )

        XCTAssertEqual(frame.levels, [0, 0.5, 1, 0])
        XCTAssertEqual(frame.peaks, [0, 0.75])
        XCTAssertEqual(frame.phase, 0.25)
    }
}
