import XCTest
@testable import PaulincheCore

final class AudioMeterScaleTests: XCTestCase {
    func testDecibelsFullScaleUsesLinearAmplitude() {
        XCTAssertEqual(AudioMeterScale.decibelsFullScale(forAmplitude: 1), 0)
        XCTAssertEqual(AudioMeterScale.decibelsFullScale(forAmplitude: 0.1) ?? 0, -20, accuracy: 0.000_001)
        XCTAssertEqual(AudioMeterScale.decibelsFullScale(forAmplitude: 0.01) ?? 0, -40, accuracy: 0.000_001)
        XCTAssertNil(AudioMeterScale.decibelsFullScale(forAmplitude: 0))
    }

    func testTwelveSegmentMeterUsesTaperedDecibelSteps() {
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0, segmentCount: 12), 0)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0.001, segmentCount: 12), 1)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0.01, segmentCount: 12), 2)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0.1, segmentCount: 12), 4)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0.5, segmentCount: 12), 7)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: pow(10, -4.0 / 20.0), segmentCount: 12), 8)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: pow(10, -1.0 / 20.0), segmentCount: 12), 11)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 1, segmentCount: 12), 12)
    }

    func testMeterRejectsLevelsBelowItsFloor() {
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: 0.000_1, segmentCount: 12), 0)
        XCTAssertEqual(AudioMeterScale.segmentBin(forAmplitude: .nan, segmentCount: 12), 0)
    }
}
