import XCTest
import PaulincheCore
@testable import PaulincheControl

final class PerformancePadResolverTests: XCTestCase {
    func testDrumKitMapsFirstAndLastPadsToInstrumentRootNotes() throws {
        var state = PaulincheAppState()
        state.song.instruments = (0..<16).map { index in
            .sample(SampleInstrument(
                name: "Instrument \(index + 1)",
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1),
                rootNote: Note(midiNote: 36 + index) ?? Note(.c, octave: 2)
            ))
        }

        XCTAssertEqual(
            PerformancePadResolver.target(forPad: 0, mode: .drumKit, state: state, noteInputOctave: 7),
            PerformancePadTarget(note: Note(midiNote: 36)!, instrumentIndex: 0)
        )
        XCTAssertEqual(
            PerformancePadResolver.target(forPad: 15, mode: .drumKit, state: state, noteInputOctave: 0),
            PerformancePadTarget(note: Note(midiNote: 51)!, instrumentIndex: 15)
        )
    }

    func testDrumKitLeavesMissingSlotsSilentAndUsesWavetableFallback() {
        var state = PaulincheAppState()
        state.song.instruments = [.wavetable(WavetableInstrument(name: "Wave"))]

        XCTAssertEqual(
            PerformancePadResolver.target(forPad: 0, mode: .drumKit, state: state, noteInputOctave: 2),
            PerformancePadTarget(note: Note(.c, octave: 4), instrumentIndex: 0)
        )
        XCTAssertNil(PerformancePadResolver.target(forPad: 1, mode: .drumKit, state: state, noteInputOctave: 2))
    }

    func testChromaticModesUseTheSelectedInstrumentAndSharedRootOctave() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableInstrument(name: "First")),
            .wavetable(WavetableInstrument(name: "Selected")),
        ]
        state.selectedInstrument = 1

        for mode in [PerformancePadMode.chromaticMonophonic, .chromaticPolyphonic] {
            XCTAssertEqual(
                PerformancePadResolver.target(forPad: 15, mode: mode, state: state, noteInputOctave: 2),
                PerformancePadTarget(note: Note(.dSharp, octave: 3), instrumentIndex: 1)
            )
        }
    }
}
