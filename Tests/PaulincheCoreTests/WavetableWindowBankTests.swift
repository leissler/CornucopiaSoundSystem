import XCTest
@testable import PaulincheCore

final class WavetableWindowBankTests: XCTestCase {
    private let ramp: [Float] = (0..<2_048).map { Float($0 % 256) / 128 - 1 }

    private func scanInstrument(stride: Int = 16, window: Int = 64) -> WavetableInstrument {
        let sample = SampleInstrument(
            name: "Ramp",
            metadata: SampleMetadata(frameCount: ramp.count, sampleRate: 16_574, channelCount: 1),
            frames: ramp
        )
        let bank = WavetableWindowBank.linearScan(sourceName: sample.name, source: ramp, windowLength: window, stride: stride)
        return WavetableInstrument(name: "Scan", waveform: .custom, frameCount: bank.frameOffsets.count,
                                   frameSize: window, windowBank: bank)
    }

    func testWindowBankMaterializesMoreFramesThanTheEditorBank() throws {
        let instrument = scanInstrument()
        let bank = try XCTUnwrap(instrument.windowBank)

        XCTAssertEqual(bank.frameOffsets.count, (ramp.count - 64) / 16 + 1)
        XCTAssertGreaterThan(instrument.frameCount, WavetableInstrument.maxFrameCount)
        XCTAssertEqual(instrument.frameCount, bank.frameOffsets.count)
        XCTAssertEqual(instrument.frames.count, instrument.frameCount * 64)
        XCTAssertEqual(Array(instrument.frames[64..<128]), Array(ramp[16..<80]))
    }

    func testLinearScanCapsAtTheWindowBankLimit() {
        let long = (0..<20_000).map { Float($0 % 7) / 7 }
        let bank = WavetableWindowBank.linearScan(sourceName: "Long", source: long, windowLength: 32, stride: 32)

        XCTAssertEqual(bank.frameOffsets.count, WavetableWindowBank.maxFrameCount)
    }

    func testProjectStoresTheSourceInsteadOfMaterializedFrames() throws {
        let instrument = scanInstrument()
        let data = try JSONEncoder().encode(instrument)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNil(object["frames"])
        XCTAssertNotNil(object["windowBank"])
        XCTAssertEqual(try JSONDecoder().decode(WavetableInstrument.self, from: data), instrument)
    }

    func testEditingFramesOrGeometryDetachesTheScan() {
        var drawn = scanInstrument()
        drawn.frames[0] = 0.5
        XCTAssertNil(drawn.windowBank)
        XCTAssertEqual(drawn.frames[0], 0.5)

        var unchanged = scanInstrument()
        let sameFrames = unchanged.frames
        unchanged.frames = sameFrames
        XCTAssertNotNil(unchanged.windowBank)

        var resized = scanInstrument()
        resized.frameCount = 8
        XCTAssertNil(resized.windowBank)
    }

    func testDetachedLargeBankSurvivesTheCodec() throws {
        var instrument = scanInstrument()
        instrument.frames[3] = 0.25
        let decoded = try JSONDecoder().decode(WavetableInstrument.self, from: JSONEncoder().encode(instrument))

        XCTAssertNil(decoded.windowBank)
        XCTAssertEqual(decoded.frameCount, instrument.frameCount)
        XCTAssertEqual(decoded.frames, instrument.frames)
    }

    func testSampleScanInstrumentStepsOneWindowPerTick() throws {
        let sample = SampleInstrument(
            name: "Tone",
            metadata: SampleMetadata(frameCount: ramp.count, sampleRate: 16_574, channelCount: 1),
            frames: ramp
        )
        let scan = try XCTUnwrap(WavetableEditor.sampleScanInstrument(from: sample))
        let macro = WavetableMacroCompiler.compile(scan)

        XCTAssertEqual(scan.frameCount, ramp.count / WavetableEditor.sampleScanWindowLength)
        XCTAssertEqual(scan.windowBank?.sourceName, "Tone")
        for tick in 0..<scan.frameCount {
            XCTAssertEqual(macro.entry(atTick: tick).frameIndex, tick)
        }
        XCTAssertEqual(macro.entry(atTick: scan.frameCount + 10).frameIndex, scan.frameCount - 1)
    }

    func testOverlappingWindowsShipOneSharedSpan() {
        var instrument = scanInstrument(stride: 16)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 1)
        let layout = OCSWavetableAdapter.layout(for: instrument, maximumEffectiveSampleRate: nil, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(layout.frameOffsets, instrument.windowBank?.frameOffsets)
        XCTAssertEqual(layout.frameByteOffset(5), 80)
        XCTAssertEqual(OCSWavetableAdapter.bankFrames(instrument, layout: layout).count, ramp.count)
        XCTAssertLessThan(ramp.count, instrument.frames.count)
    }

    func testDistantWindowsStayContiguousCopies() {
        var instrument = scanInstrument(stride: 256, window: 32)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 1)
        let layout = OCSWavetableAdapter.layout(for: instrument, maximumEffectiveSampleRate: nil, profile: .amiga500OCSPAL512K)

        XCTAssertNil(layout.frameOffsets)
        XCTAssertEqual(layout.frameByteOffset(5), 5 * 32)
    }

    func testReducedTargetFrameSizeScalesSharedOffsets() {
        var instrument = scanInstrument(stride: 16)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 1)
        let profile = TargetProfile.amiga500OCSPAL512K
        let layout = OCSWavetableAdapter.layout(
            for: instrument,
            maximumEffectiveSampleRate: profile.safeMaxSampleRate * 1.5,
            profile: profile
        )

        XCTAssertEqual(layout.targetFrameSize, 32)
        XCTAssertEqual(layout.frameByteOffset(5), 40)
        XCTAssertGreaterThanOrEqual(
            OCSWavetableAdapter.bankFrames(instrument, layout: layout).count,
            layout.maximumFrameByteOffset(frameCount: instrument.frameCount) + layout.targetFrameSize
        )
    }
}
