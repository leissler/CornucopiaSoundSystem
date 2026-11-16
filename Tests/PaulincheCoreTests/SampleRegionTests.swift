import XCTest
@testable import PaulincheCore

final class SampleRegionTests: XCTestCase {
    private func makeSample(frameCount: Int = 100, startOffsetFrame: Int = 0, endFrame: Int? = nil, loop: SampleLoop? = nil) -> SampleInstrument {
        SampleInstrument(
            name: "Region",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: 8_363, channelCount: 1),
            frames: Array(repeating: 0.5, count: frameCount),
            startOffsetFrame: startOffsetFrame,
            endFrame: endFrame,
            loop: loop
        )
    }

    private func assertFrames(_ actual: [Float], _ expected: [Float], accuracy: Float = 0.0001) {
        XCTAssertEqual(actual.count, expected.count)
        for (actualFrame, expectedFrame) in zip(actual, expected) {
            XCTAssertEqual(actualFrame, expectedFrame, accuracy: accuracy)
        }
    }

    func testEndFrameDefaultsToNaturalEnd() {
        let sample = makeSample()
        XCTAssertNil(sample.endFrame)
        XCTAssertEqual(sample.effectiveEndFrame, 100)
        XCTAssertEqual(sample.activeFrameRange, 0..<100)
    }

    func testEndFrameAtOrPastNaturalEndCollapsesToNil() {
        XCTAssertNil(makeSample(endFrame: 100).endFrame)
        XCTAssertNil(makeSample(endFrame: 4_000).endFrame)
        XCTAssertEqual(makeSample(endFrame: 99).endFrame, 99)
    }

    func testEndFrameClampsAboveStartOffset() {
        let sample = makeSample(startOffsetFrame: 40, endFrame: 10)
        XCTAssertEqual(sample.endFrame, 41)
        XCTAssertEqual(sample.activeFrameRange, 40..<41)
    }

    func testSetRegionEndSanitizes() {
        var sample = makeSample(startOffsetFrame: 20)
        sample.setRegionEnd(60)
        XCTAssertEqual(sample.endFrame, 60)
        sample.setRegionEnd(nil)
        XCTAssertNil(sample.endFrame)
        sample.setRegionEnd(150)
        XCTAssertNil(sample.endFrame)
        sample.setRegionEnd(5)
        XCTAssertEqual(sample.endFrame, 21)
    }

    func testReplaceFramesResanitizesRegion() {
        var sample = makeSample(endFrame: 80)
        sample.replaceFrames(Array(repeating: 0.25, count: 50))
        XCTAssertNil(sample.endFrame)

        sample = makeSample(endFrame: 30)
        sample.replaceFrames(Array(repeating: 0.25, count: 50))
        XCTAssertEqual(sample.endFrame, 30)
    }

    func testLoopInterpolationWrapsAtLoopEndBeforeTrailingMaterial() {
        let sample = SampleInstrument(
            name: "Loop Interpolation",
            metadata: SampleMetadata(frameCount: 5, sampleRate: 8_363, channelCount: 1),
            frames: [0.1, 0.2, 0.3, 0.4, -0.9],
            loop: SampleLoop(startFrame: 1, endFrame: 4)
        )

        XCTAssertEqual(sample.playbackInterpolationUpperFrame(after: 2), 3)
        XCTAssertEqual(sample.playbackInterpolationUpperFrame(after: 3), 1)
    }

    func testCodecRoundTripsRegionEnd() throws {
        let sample = makeSample(startOffsetFrame: 10, endFrame: 70)
        let data = try JSONEncoder().encode(sample)
        let decoded = try JSONDecoder().decode(SampleInstrument.self, from: data)
        XCTAssertEqual(decoded.startOffsetFrame, 10)
        XCTAssertEqual(decoded.endFrame, 70)
    }

    func testLegacyPayloadWithoutEndFrameDecodesAsUnset() throws {
        let sample = makeSample()
        var json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(sample)) as? [String: Any]
        )
        json.removeValue(forKey: "endFrame")
        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(SampleInstrument.self, from: data)
        XCTAssertNil(decoded.endFrame)
        XCTAssertEqual(decoded.effectiveEndFrame, 100)
    }

    func testUnsetEndEncodesWithoutKey() throws {
        let data = try JSONEncoder().encode(makeSample())
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(json["endFrame"])
    }

    func testNormalizeScalesEntireSampleToFullPeak() {
        var sample = SampleInstrument(
            name: "Normalize",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_363, channelCount: 1),
            frames: [-0.25, 0.5, -0.75, 0.5],
            startOffsetFrame: 1,
            endFrame: 3
        )

        XCTAssertTrue(sample.normalizeFramePeak())
        assertFrames(sample.frames, [-1.0 / 3.0, 2.0 / 3.0, -1.0, 2.0 / 3.0])
        XCTAssertEqual(sample.startOffsetFrame, 1)
        XCTAssertEqual(sample.endFrame, 3)
    }

    func testNormalizeRemovesDCOffsetBeforeScaling() {
        var sample = SampleInstrument(
            name: "NormalizeDC",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_363, channelCount: 1),
            frames: [0.5, 0.1, 0.3, 0.1]
        )

        XCTAssertTrue(sample.normalizeFramePeak())
        assertFrames(sample.frames, [1.0, -0.6, 0.2, -0.6])
    }

    func testNormalizeCentersSampleAlreadyAtFullPeak() {
        var sample = SampleInstrument(
            name: "NormalizeOffsetPeak",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 8_363, channelCount: 1),
            frames: [1.0, 0.0, 0.5, 0.5]
        )

        XCTAssertTrue(sample.normalizeFramePeak())
        assertFrames(sample.frames, [1.0, -1.0, 0.0, 0.0])
    }

    func testReverseMirrorsFramesAndSampleMarkers() {
        var sample = SampleInstrument(
            name: "Reverse",
            metadata: SampleMetadata(frameCount: 8, sampleRate: 8_363, channelCount: 1),
            frames: [-0.9, -0.6, -0.3, 0, 0.2, 0.4, 0.6, 0.8],
            startOffsetFrame: 1,
            endFrame: 5,
            loop: SampleLoop(startFrame: 2, endFrame: 4)
        )

        XCTAssertTrue(sample.reverseFrameOrder())
        assertFrames(sample.frames, [0.8, 0.6, 0.4, 0.2, 0, -0.3, -0.6, -0.9])
        XCTAssertEqual(sample.startOffsetFrame, 3)
        XCTAssertEqual(sample.endFrame, 7)
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 4, endFrame: 6))
    }

    func testFadeOnlyAffectsMaterialOutsideActiveRegion() {
        var sample = SampleInstrument(
            name: "Fade",
            metadata: SampleMetadata(frameCount: 8, sampleRate: 8_363, channelCount: 1),
            frames: Array(repeating: 1, count: 8),
            startOffsetFrame: 3,
            endFrame: 6
        )

        XCTAssertTrue(sample.fadeOutsideActiveRegion())
        assertFrames(sample.frames, [0, 0.5, 1, 1, 1, 1, 1, 0])
    }

    func testCrossFadeLoopSeamSmoothsBothSidesWithoutMovingLoopPoints() {
        var sample = SampleInstrument(
            name: "Cross-Fade",
            metadata: SampleMetadata(frameCount: 24, sampleRate: 1_000, channelCount: 1),
            frames: (0..<24).map { Float($0) / 24 },
            loop: SampleLoop(startFrame: 4, endFrame: 24)
        )
        let originalFrames = sample.frames
        let originalLoop = sample.loop

        XCTAssertTrue(sample.crossFadeLoopSeam(durationMilliseconds: 5, strengthPercent: 100))
        XCTAssertEqual(sample.loop, originalLoop)
        XCTAssertEqual(sample.frames[23], sample.frames[4], accuracy: 0.0001)
        XCTAssertNotEqual(sample.frames[22], originalFrames[22])
        XCTAssertNotEqual(sample.frames[5], originalFrames[5])
        XCTAssertEqual(sample.frames[18], originalFrames[18], accuracy: 0.0001)
        XCTAssertEqual(sample.frames[9], originalFrames[9], accuracy: 0.0001)
    }

    func testCrossFadeLoopSeamStrengthControlsSeamSmoothing() {
        var sample = SampleInstrument(
            name: "Cross-Fade",
            metadata: SampleMetadata(frameCount: 24, sampleRate: 1_000, channelCount: 1),
            frames: (0..<24).map { Float($0) / 24 },
            loop: SampleLoop(startFrame: 4, endFrame: 24)
        )
        let originalDifference = abs(sample.frames[23] - sample.frames[4])

        XCTAssertTrue(sample.crossFadeLoopSeam(durationMilliseconds: 5, strengthPercent: 50))
        let resultingDifference = abs(sample.frames[23] - sample.frames[4])
        XCTAssertGreaterThan(resultingDifference, 0)
        XCTAssertLessThan(resultingDifference, originalDifference)
    }

    func testBakeReverseLoopInsertsMirroredLoopAndExtendsLoopEnd() {
        var sample = SampleInstrument(
            name: "Reverse Loop",
            metadata: SampleMetadata(frameCount: 8, sampleRate: 8_363, channelCount: 1),
            frames: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8],
            startOffsetFrame: 1,
            endFrame: 7,
            loop: SampleLoop(startFrame: 2, endFrame: 5)
        )

        XCTAssertTrue(sample.bakeReverseLoop())
        assertFrames(sample.frames, [0.1, 0.2, 0.3, 0.4, 0.5, 0.5, 0.4, 0.3, 0.6, 0.7, 0.8])
        XCTAssertEqual(sample.metadata.frameCount, 11)
        XCTAssertEqual(sample.startOffsetFrame, 1)
        XCTAssertEqual(sample.endFrame, 10)
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 2, endFrame: 8))
    }
}

extension SampleRegionTests {
    func testApplyResampledFramesScalesRegionAndLoopMarkers() {
        var sample = SampleInstrument(
            name: "Resampled",
            metadata: SampleMetadata(frameCount: 1_000, sampleRate: 44_100, channelCount: 1),
            frames: (0..<1_000).map { Float($0 % 2 == 0 ? 0.5 : -0.5) },
            loop: SampleLoop(startFrame: 200, endFrame: 600)
        )
        sample.startOffsetFrame = 100
        sample.setRegionEnd(800)
        sample.variance.startOffsetFrames = 40

        sample.applyResampledFrames(
            (0..<500).map { Float($0 % 2 == 0 ? 0.5 : -0.5) },
            sampleRate: 22_050
        )

        XCTAssertEqual(sample.metadata.sampleRate, 22_050)
        XCTAssertEqual(sample.metadata.frameCount, 500)
        XCTAssertEqual(sample.frames.count, 500)
        XCTAssertEqual(sample.startOffsetFrame, 50)
        XCTAssertEqual(sample.endFrame, 400)
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 100, endFrame: 300))
        XCTAssertEqual(sample.variance.startOffsetFrames, 20)
    }
}
