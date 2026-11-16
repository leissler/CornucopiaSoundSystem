import XCTest
@testable import PaulincheEngine

final class SampleResamplerTests: XCTestCase {
    private func sine(frequency: Double, sampleRate: Double, seconds: Double) -> [Float] {
        let count = Int(sampleRate * seconds)
        return (0..<count).map { Float(sin(2 * .pi * frequency * Double($0) / sampleRate)) * 0.8 }
    }

    private func zeroCrossings(_ frames: [Float]) -> Int {
        zip(frames, frames.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
    }

    func testIdenticalRatesPassFramesThroughUntouched() {
        let frames = sine(frequency: 440, sampleRate: 44_100, seconds: 0.1)
        XCTAssertEqual(SampleResampler.resample(frames, from: 44_100, to: 44_100), frames)
    }

    func testDownsamplingHalvesLengthAndKeepsPitch() {
        let frames = sine(frequency: 440, sampleRate: 44_100, seconds: 0.5)
        let resampled = SampleResampler.resample(frames, from: 44_100, to: 22_050)

        XCTAssertEqual(Double(resampled.count), Double(frames.count) / 2, accuracy: 64)
        // Same duration, same frequency: the zero-crossing count must survive
        // the conversion (440 Hz over 0.5 s ≈ 440 crossings either way).
        XCTAssertEqual(Double(zeroCrossings(resampled)), Double(zeroCrossings(frames)), accuracy: 8)
        XCTAssertLessThanOrEqual(resampled.map { abs($0) }.max() ?? 0, 1)
    }

    func testUpsamplingScalesLengthAndKeepsPitch() {
        let frames = sine(frequency: 220, sampleRate: 8_363, seconds: 0.5)
        let resampled = SampleResampler.resample(frames, from: 8_363, to: 22_050)

        let expected = Double(frames.count) * 22_050 / 8_363
        XCTAssertEqual(Double(resampled.count), expected, accuracy: 64)
        XCTAssertEqual(Double(zeroCrossings(resampled)), Double(zeroCrossings(frames)), accuracy: 8)
    }

    func testEmptyInputStaysEmpty() {
        XCTAssertTrue(SampleResampler.resample([], from: 44_100, to: 22_050).isEmpty)
    }
}
