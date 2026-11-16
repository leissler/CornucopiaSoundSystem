import Foundation
import XCTest
@testable import PaulincheCore

final class InstrumentStepSequenceTests: XCTestCase {
    func testIntroductionLoopHoldAndEditingKeepStepIdentity() {
        var sequence = InstrumentStepSequence(isEnabled: true, ticksPerStep: 2, loopStart: 1,
            steps: [.init(id: 10, pitch: -12), .init(id: 20, pitch: 7, volume: 0), .init(id: 30, pitch: 12, volume: 32)])
        XCTAssertEqual((0..<10).map { sequence.step(atTick: $0).pitch }, [-12, -12, 7, 7, 12, 12, 7, 7, 12, 12])
        sequence.loopStart = nil
        XCTAssertEqual(sequence.step(atTick: 500).pitch, 12)
        sequence.loopStart = 1
        sequence.moveStep(id: 20, by: 1)
        XCTAssertEqual(sequence.loopStart, 2)
        sequence.removeStep(id: 10)
        XCTAssertEqual(sequence.loopStart, 1)
        sequence.appendStep()
        XCTAssertEqual(Set(sequence.steps.map(\.id)).count, sequence.steps.count)
        var malformed = sequence
        malformed.ticksPerStep = 0
        malformed.steps[0].pitch = 400
        malformed.steps[0].volume = -100
        XCTAssertEqual(malformed.normalized().ticksPerStep, 1)
        XCTAssertEqual(malformed.normalized().steps[0].pitch, 24)
        XCTAssertEqual(malformed.normalized().steps[0].volume, 0)
    }

    func testOldCodecStaysUnchangedAndCommandPreservesSequence() throws {
        let wave = WavetableInstrument(name: "Sequence")
        let old = try JSONEncoder().encode(wave.synthProgram)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("stepSequence"))
        XCTAssertEqual(try JSONDecoder().decode(WavetableSynthProgram.self, from: old), wave.synthProgram)
        var state = PaulincheAppState(song: PaulincheSong(instruments: [.wavetable(wave)]))
        let sequence = InstrumentStepSequence(isEnabled: true, ticksPerStep: 3, loopStart: nil,
            steps: [.init(id: 0), .init(id: 1, pitch: 12, volume: 32)])
        PaulincheCommandExecutor.execute(.setInstrumentStepSequence,
            payload: .instrumentStepSequence(.init(instrumentID: wave.id, sequence: sequence)), state: &state)
        guard case let .wavetable(edited) = state.song.instruments[0] else { return XCTFail() }
        XCTAssertEqual(edited.synthProgram.stepSequence, sequence)
        XCTAssertEqual(try JSONDecoder().decode(WavetableInstrument.self, from: JSONEncoder().encode(edited)), edited)
    }

    func testPitchVolumeAndNoteRelativeLoopEvenWithBeatAnchor() {
        var wave = WavetableInstrument(name: "Octaves", frameSize: 32)
        wave.synthProgram.stepSequence = .init(isEnabled: true, ticksPerStep: 2, loopStart: 1,
            steps: [.init(id: 0), .init(id: 1, pitch: 12, volume: 32), .init(id: 2, pitch: -12, volume: 0)])
        let macro = WavetableMacroCompiler.compile(wave)
        XCTAssertEqual(macro.loopStart, 2)
        XCTAssertEqual(macro.entries.map(\.periodScale), [256, 256, 128, 128, 512, 512])
        XCTAssertEqual(macro.entries.map(\.volumeScale), [64, 64, 32, 32, 0, 0])
        for tick in 0..<200 {
            XCTAssertEqual(macro.entry(atTick: tick), macro.entry(atTick: tick, anchorTick: 17))
        }
    }

    func testSequenceNeverDecimatesOrTruncatesWhenCombinedWithSlowBankAndEnvelope() {
        var wave = WavetableInstrument(name: "Slow bank", frameCount: 8, frameSize: 32)
        wave.synthProgram.timbreSweep = .init(isEnabled: true, duration: 4, loopMode: .pingPong)
        wave.synthProgram.amplitudeEnvelope = .init(isEnabled: true, attack: 0.1, decay: 0.2, sustain: 0.5)
        let base = WavetableMacroCompiler.compile(wave)
        XCTAssertGreaterThan(base.ticksPerEntry, 1)
        wave.synthProgram.stepSequence = .init(isEnabled: true, ticksPerStep: 3, loopStart: 1,
            steps: [.init(id: 0), .init(id: 1, pitch: 12, volume: 32), .init(id: 2, volume: 0), .init(id: 3, pitch: -12)])
        let macro = WavetableMacroCompiler.compile(wave)
        XCTAssertEqual(macro.ticksPerEntry, 1)
        for tick in 0..<5000 {
            let index = macro.entryIndex(atTick: tick, anchorTick: nil)
            let entry = macro.entries[index]
            XCTAssertEqual(entry.frameIndex, base.entry(atTick: tick).frameIndex)
            let step = wave.synthProgram.stepSequence.step(atTick: tick)
            if step.volume == 0 { XCTAssertEqual(entry.volumeScale, 0) }
            XCTAssertEqual(base.entry(atTick: macro.bankTick(atEntry: index)).frameIndex, entry.frameIndex)
        }
    }

    func testHoldLastAndZeroVolumeDoNotTerminateTheVoice() {
        var wave = WavetableInstrument(name: "Gate")
        wave.synthProgram.stepSequence = .init(isEnabled: true, loopStart: nil,
            steps: [.init(id: 0, volume: 0), .init(id: 1, pitch: 7, volume: 64)])
        let macro = WavetableMacroCompiler.compile(wave)
        XCTAssertEqual(macro.entry(atTick: 0).volumeScale, 0)
        XCTAssertEqual(macro.entry(atTick: 1000).volumeScale, 64)
        XCTAssertEqual(macro.entry(atTick: 1000).periodScale, 171)
    }
}
