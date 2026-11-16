import XCTest
@testable import PaulincheEngine

final class AUPluginWindowSizingTests: XCTestCase {
    private let screen = CGSize(width: 2_000, height: 1_200)

    func testPreferredContentSizeWinsWhenPlausible() {
        let size = AUPluginWindowSizing.initialContentSize(
            preferred: CGSize(width: 900, height: 620),
            fitting: CGSize(width: 500, height: 400),
            frame: CGSize(width: 300, height: 200),
            screenVisible: screen
        )
        XCTAssertEqual(size, CGSize(width: 900, height: 620))
    }

    func testImplausiblePreferredFallsThroughToFittingThenFrame() {
        let viaFitting = AUPluginWindowSizing.initialContentSize(
            preferred: .zero,
            fitting: CGSize(width: 640, height: 480),
            frame: CGSize(width: 1_024, height: 768),
            screenVisible: screen
        )
        XCTAssertEqual(viaFitting, CGSize(width: 640, height: 480))

        let viaFrame = AUPluginWindowSizing.initialContentSize(
            preferred: CGSize(width: 1, height: 1),
            fitting: CGSize(width: 39, height: 39),
            frame: CGSize(width: 1_024, height: 768),
            screenVisible: screen
        )
        XCTAssertEqual(viaFrame, CGSize(width: 1_024, height: 768))
    }

    func testNoAnswerAtAllUsesFallback() {
        let size = AUPluginWindowSizing.initialContentSize(
            preferred: .zero,
            fitting: .zero,
            frame: .zero,
            screenVisible: screen
        )
        XCTAssertEqual(size, AUPluginWindowSizing.fallback)
    }

    func testOversizedPluginIsClampedToNinetyPercentOfScreen() {
        let size = AUPluginWindowSizing.initialContentSize(
            preferred: CGSize(width: 4_000, height: 3_000),
            fitting: .zero,
            frame: .zero,
            screenVisible: screen
        )
        XCTAssertEqual(size, CGSize(width: 1_800, height: 1_080))
    }

    func testTinyButPlausibleSizeIsRaisedToMinimum() {
        let size = AUPluginWindowSizing.initialContentSize(
            preferred: CGSize(width: 200, height: 90),
            fitting: .zero,
            frame: .zero,
            screenVisible: screen
        )
        XCTAssertEqual(size, AUPluginWindowSizing.minimum)
    }

    func testUnknownScreenLeavesChosenSizeUnclamped() {
        let size = AUPluginWindowSizing.initialContentSize(
            preferred: CGSize(width: 4_000, height: 3_000),
            fitting: .zero,
            frame: .zero,
            screenVisible: .zero
        )
        XCTAssertEqual(size, CGSize(width: 4_000, height: 3_000))
    }
}
