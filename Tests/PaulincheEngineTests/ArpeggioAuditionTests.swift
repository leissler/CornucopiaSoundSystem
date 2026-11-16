import XCTest
@testable import PaulincheCore
@testable import PaulincheEngine

/// Dedicated arpeggio key mode: two or more held notes cycle the single
/// ringing voice root → x → y per tick, mirroring the `0xy` pattern effect.
final class ArpeggioAuditionTests: XCTestCase {
    private static let tickFrames = 64

    /// A one-period square at the engine rate: played at its root the voice
    /// alternates sign every frame; +12 semitones doubles the increment so the
    /// two-frame loop lands on the same frame forever — sign flips vanish.
    /// That makes the arpeggio step audible to the test as a flip-rate change.
    private func makeSquare() -> SampleInstrument {
        SampleInstrument(
            name: "Square",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 44_100, channelCount: 1),
            frames: [1, -1],
            rootNote: Note(.c, octave: 4),
            loop: SampleLoop(startFrame: 0, endFrame: 2)
        )
    }

    private func makeEngine() -> InstrumentAuditionEngine {
        let engine = InstrumentAuditionEngine(
            outputGain: 1,
            masterGain: 1,
            manualRenderingForTesting: true
        )
        engine.setVoiceMode(.arpeggio)
        engine.setArpeggioTickSeconds(Double(Self.tickFrames) / 44_100)
        return engine
    }

    private func signFlips<S: Sequence>(_ samples: S) -> Int where S.Element == Float {
        var flips = 0
        var previous: Float?
        for sample in samples {
            if let previous, previous * sample < 0 {
                flips += 1
            }
            previous = sample
        }
        return flips
    }

    func testHeldChordCyclesPitchPerTickAndKeepsTheVoiceLegato() throws {
        let engine = makeEngine()
        let square = makeSquare()

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(square))
        let solo = engine.renderFramesForTesting(16)
        XCTAssertGreaterThan(signFlips(solo), 10, "the root note alternates every frame")

        try engine.noteOn(Note(.c, octave: 5), velocity: 127, instrument: .sample(square))
        let chord = engine.renderFramesForTesting(Self.tickFrames * 3)

        let stepRoot = chord[8..<(Self.tickFrames - 8)]
        let stepX = chord[(Self.tickFrames + 8)..<(Self.tickFrames * 2 - 8)]
        let stepY = chord[(Self.tickFrames * 2 + 8)..<(Self.tickFrames * 3 - 8)]
        XCTAssertGreaterThan(signFlips(stepRoot), 20, "tick 0 plays the root")
        XCTAssertEqual(signFlips(stepX), 0, "tick 1 plays +12 semitones (doubled increment)")
        XCTAssertGreaterThan(signFlips(stepY), 20, "a two-note chord returns to the root on tick 2")
        XCTAssertTrue(chord.allSatisfy { $0 != 0 }, "the chord join must not retrigger or silence the voice")
    }

    func testReleasingAChordToneUpdatesOffsetsWithoutRetriggering() throws {
        let engine = makeEngine()
        let square = makeSquare()

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(square))
        try engine.noteOn(Note(.c, octave: 5), velocity: 127, instrument: .sample(square))
        _ = engine.renderFramesForTesting(Self.tickFrames)

        // The non-carrier chord tone lifts: back to a plain single note without
        // any gap — the chord-swap-over-common-tones case.
        engine.noteOff(Note(.c, octave: 5))
        let solo = engine.renderFramesForTesting(Self.tickFrames * 2)
        XCTAssertTrue(solo.allSatisfy { $0 != 0 })
        XCTAssertGreaterThan(signFlips(solo), Self.tickFrames * 2 - 8, "no tick keeps the +12 offset")
    }

    func testReleasingTheCarrierFallsBackToTheRemainingHeldNote() throws {
        let engine = makeEngine()
        let square = makeSquare()

        try engine.noteOn(Note(.c, octave: 4), velocity: 127, instrument: .sample(square))
        try engine.noteOn(Note(.c, octave: 5), velocity: 127, instrument: .sample(square))
        _ = engine.renderFramesForTesting(8)

        engine.noteOff(Note(.c, octave: 4))
        let solo = engine.renderFramesForTesting(Self.tickFrames)
        XCTAssertTrue(solo.contains { $0 != 0 }, "the remaining held note keeps sounding")
        XCTAssertEqual(signFlips(solo.dropFirst(8)), 0, "it sounds at its own pitch (+12 — no flips)")
    }
}
