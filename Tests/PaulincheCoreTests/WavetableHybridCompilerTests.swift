import XCTest
@testable import PaulincheCore

final class WavetableHybridCompilerTests: XCTestCase {
    func testPureWavetableKeepsItsOriginalFrameBank() {
        let wavetable = WavetableInstrument(
            name: "Pure",
            waveform: .custom,
            frameCount: 1,
            frameSize: 16,
            frames: Array(repeating: 0.25, count: 16)
        )

        let asset = WavetableHybridCompiler.compile(wavetable)

        XCTAssertEqual(asset.bodyOffsetBytes, 0)
        XCTAssertEqual(asset.frames, wavetable.frames)
    }

    func testHybridCompilerNormalizesAttackAndBakesFrameZeroCrossfade() {
        let normalizedRate = 16 * 261.625_565
        var wavetable = WavetableInstrument(
            name: "Hybrid",
            waveform: .custom,
            frameCount: 1,
            frameSize: 16,
            frames: Array(repeating: 1, count: 16)
        )
        wavetable.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 20, sampleRate: normalizedRate, channelCount: 1),
            frames: Array(repeating: -1, count: 20),
            rootNote: Note(.c, octave: 4),
            level: 0.5,
            crossfadeCycles: 1
        )

        let asset = WavetableHybridCompiler.compile(wavetable)

        XCTAssertEqual(asset.bodyOffsetBytes, 20)
        XCTAssertEqual(asset.frames.count, 36)
        XCTAssertEqual(asset.frames[0], -0.5, accuracy: 0.000_1)
        XCTAssertEqual(asset.frames[4], -0.5, accuracy: 0.000_1)
        XCTAssertGreaterThan(asset.frames[19], 0.8)
        XCTAssertEqual(asset.frames[20], 1, accuracy: 0.000_1)
    }
}
