import XCTest
@testable import PaulincheCore

final class SampleMixerTests: XCTestCase {
    private func sample(
        value: Float,
        count: Int,
        rate: Double = 44_100,
        root: Note = Note(.c, octave: 4)
    ) -> SampleInstrument {
        SampleInstrument(
            name: "s",
            metadata: SampleMetadata(frameCount: count, sampleRate: rate, channelCount: 1),
            frames: [Float](repeating: value, count: count),
            rootNote: root
        )
    }

    private func options(rate: Double = 44_100, normalize: Bool = false) -> SampleMixer.Options {
        SampleMixer.Options(name: "mix", rootNote: Note(.c, octave: 4), sampleRate: rate, normalize: normalize)
    }

    func testMixSumsLayers() {
        let out = SampleMixer.mix(
            layers: [.init(sample: sample(value: 0.3, count: 100)), .init(sample: sample(value: 0.3, count: 100))],
            options: options()
        )
        XCTAssertEqual(out.frames.count, 100)
        XCTAssertEqual(out.frames[50], 0.6, accuracy: 0.001)
    }

    func testOffsetDelaysLayerAndExtendsLength() {
        let out = SampleMixer.mix(
            layers: [
                .init(sample: sample(value: 0.5, count: 100)),
                .init(sample: sample(value: 0.5, count: 100), offsetFrames: 50),
            ],
            options: options()
        )
        XCTAssertEqual(out.frames.count, 150)
        XCTAssertEqual(out.frames[10], 0.5, accuracy: 0.001)   // first layer only
        XCTAssertEqual(out.frames[60], 1.0, accuracy: 0.001)   // both overlap
        XCTAssertEqual(out.frames[120], 0.5, accuracy: 0.001)  // second layer tail only
    }

    func testRenderNoteOctaveUpHalvesLength() {
        let out = SampleMixer.mix(
            layers: [.init(sample: sample(value: 0.5, count: 100), renderNote: Note(.c, octave: 5))],
            options: options()
        )
        XCTAssertEqual(out.frames.count, 50)
    }

    func testLowerOutputRateHalvesLength() {
        let out = SampleMixer.mix(
            layers: [.init(sample: sample(value: 0.5, count: 100, rate: 44_100))],
            options: options(rate: 22_050)
        )
        XCTAssertEqual(out.frames.count, 50)
    }

    func testNormalizeScalesPeakBelowClip() {
        let out = SampleMixer.mix(
            layers: [.init(sample: sample(value: 0.9, count: 50)), .init(sample: sample(value: 0.9, count: 50))],
            options: options(normalize: true)
        )
        let peak = out.frames.map { abs($0) }.max() ?? 0
        XCTAssertEqual(peak, SampleMixer.normalizedPeak, accuracy: 0.001)
    }

    func testShorterLoopedLayerSustainsToFillLength() {
        let shortLooped = SampleInstrument(
            name: "loop",
            metadata: SampleMetadata(frameCount: 20, sampleRate: 44_100, channelCount: 1),
            frames: [Float](repeating: 0.5, count: 20),
            rootNote: Note(.c, octave: 4),
            loop: SampleLoop(startFrame: 0, endFrame: 20)
        )
        let long = sample(value: 0.5, count: 100)

        let out = SampleMixer.mix(layers: [.init(sample: shortLooped), .init(sample: long)], options: options())

        XCTAssertEqual(out.frames.count, 100)
        // Past the looped sample's 20 frames it still contributes (0.5 + 0.5), rather than
        // going silent and leaving only the long layer (0.5).
        XCTAssertEqual(out.frames[80], 1.0, accuracy: 0.001)
    }

    func testGainScalesLayer() {
        let out = SampleMixer.mix(
            layers: [.init(sample: sample(value: 0.8, count: 40), gain: 0.5)],
            options: options()
        )
        XCTAssertEqual(out.frames[20], 0.4, accuracy: 0.001)
    }
}
