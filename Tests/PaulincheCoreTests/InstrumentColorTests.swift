import XCTest
@testable import PaulincheCore

final class InstrumentColorTests: XCTestCase {
    func testFallbackPaletteIsStableAndWraps() {
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 0), .red)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 1), .cyan)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 8), .violet)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 9), .azure)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 15), .rose)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: 16), .red)
        XCTAssertEqual(InstrumentColor.fallback(forInstrumentIndex: -1), .red)
    }

    func testAutomaticPaletteUsesDistinctMK3FamiliesBeforeNeighbouringHues() {
        XCTAssertEqual(
            InstrumentColor.automaticAssignmentOrder,
            [
                .red, .cyan, .yellow, .blue, .green, .magenta, .orange, .lime, .violet,
                .azure, .amber, .indigo, .mint, .pink, .scarlet, .rose,
            ]
        )
        XCTAssertEqual(Set(InstrumentColor.automaticAssignmentOrder), Set(InstrumentColor.allCases))
    }

    func testVerticalGradientUsesStableSharedColorStops() {
        XCTAssertEqual(
            InstrumentColor.red.verticalGradientRGB,
            InstrumentColorVerticalGradient(
                top: InstrumentColorRGB(red: 255, green: 82, blue: 82),
                center: InstrumentColorRGB(red: 255, green: 0, blue: 0),
                bottom: InstrumentColorRGB(red: 184, green: 0, blue: 0)
            )
        )
        XCTAssertEqual(
            InstrumentColor.mint.verticalGradientRGB,
            InstrumentColorVerticalGradient(
                top: InstrumentColorRGB(red: 82, green: 255, blue: 168),
                center: InstrumentColorRGB(red: 0, green: 255, blue: 127),
                bottom: InstrumentColorRGB(red: 0, green: 184, blue: 91)
            )
        )
    }

    func testSampleAndWavetableColorsRoundTrip() throws {
        let sample = SampleInstrument(
            name: "Colored Sample",
            color: .amber,
            metadata: SampleMetadata(frameCount: 0, sampleRate: 44_100, channelCount: 1)
        )
        let wavetable = WavetableInstrument(name: "Colored Synth", color: .violet)

        XCTAssertEqual(
            try JSONDecoder().decode(SampleInstrument.self, from: JSONEncoder().encode(sample)).color,
            .amber
        )
        XCTAssertEqual(
            try JSONDecoder().decode(WavetableInstrument.self, from: JSONEncoder().encode(wavetable)).color,
            .violet
        )
    }

    func testMissingColorDecodesAsAutomaticFallback() throws {
        let sample = SampleInstrument(
            name: "Legacy Sample",
            metadata: SampleMetadata(frameCount: 0, sampleRate: 44_100, channelCount: 1)
        )
        let wavetable = WavetableInstrument(name: "Legacy Synth")

        let decodedSample = try JSONDecoder().decode(
            SampleInstrument.self,
            from: JSONEncoder().encode(sample)
        )
        let decodedWavetable = try JSONDecoder().decode(
            WavetableInstrument.self,
            from: JSONEncoder().encode(wavetable)
        )

        XCTAssertNil(decodedSample.color)
        XCTAssertNil(decodedWavetable.color)
    }
}
