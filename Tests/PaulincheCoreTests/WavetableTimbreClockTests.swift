import Foundation
import XCTest
@testable import PaulincheCore

final class WavetableTimbreClockTests: XCTestCase {
    func testPatternClockSurvivesRetriggersWhileEnvelopesRestart() {
        let wave = instrument()
        let base = WavetableMacroCompiler.compile(wave)
        XCTAssertGreaterThan(base.ticksPerEntry, 1)
        // Odd anchors exercise phase offsets between two held macro entries.
        for anchor in [0, 39, 80, 121, 160, 319] {
            let variant = base.anchoringTimbre(atTick: anchor)
            for tick in 0..<700 {
                let entry = variant.entry(atTick: tick)
                XCTAssertEqual(entry.frameIndex, base.entry(atTick: anchor + tick).frameIndex)
                XCTAssertEqual(entry.volumeScale, base.entry(atTick: tick).volumeScale)
                XCTAssertEqual(entry.periodScale, base.entry(atTick: tick).periodScale)
            }
        }
        XCTAssertNotEqual(base.anchoringTimbre(atTick: 80).entries[0].frameIndex, base.entries[0].frameIndex)
        XCTAssertEqual(base.anchoringTimbre(atTick: 80).entries[0].volumeScale, 0)
    }

    func testOldProgramsKeepNoteClockAndNativeProjectsStorePatternClock() throws {
        let old = try JSONDecoder().decode(WavetableSynthProgram.self, from: Data("{}".utf8))
        XCTAssertEqual(old.timbreClock, .note)
        var song = PaulincheSong()
        song.instruments = [.wavetable(instrument())]
        let data = try PaulincheProjectCodec.encode(song)
        XCTAssertEqual(try PaulincheProjectCodec.decode(data), song)
        XCTAssertEqual(WavetableTimbreClock.patternTick(row: 3, baseSpeed: 6, groove: [5, 6]), 16)
    }

    func testReferenceFollowsPatternOnNoteOnlyRetriggers() throws {
        var song = PaulincheSong()
        song.speed = 5
        song.groove = [5, 5]
        let wave = instrument()
        song.instruments = [.wavetable(wave)]
        for row in [0, 8, 16, 24] {
            song.patterns[0].rows[row].cells[0] = PatternCell(
                note: Note(.c, octave: 3), instrument: row == 0 ? 0 : nil, volume: 48
            )
        }
        let base = WavetableMacroCompiler.compile(wave)
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: song)
        for tick in trace.ticks where tick.localRow < 32 {
            let time = tick.localRow * 5 + tick.tick
            let channel = try XCTUnwrap(tick.channels.first)
            XCTAssertEqual(Int(channel.frameByteOffset ?? 0) / wave.frameSize, base.entry(atTick: time).frameIndex)
        }
    }

    func testTargetRejectsOrderDependentInstrumentMemoryAndCountsMacroVariants() {
        var song = PaulincheSong()
        song.instruments = [.wavetable(instrument())]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.e, octave: 3))
        XCTAssertGreaterThan(WavetablePatternTimbre.macroBytes(song: song), 0)
        XCTAssertTrue(WavetablePatternTimbre.findings(song: song).isEmpty)
        var second = Pattern(id: 1)
        second.rows[0].cells[0] = PatternCell(note: Note(.g, octave: 3))
        song.patterns.append(second)
        song.orders.append(OrderEntry(patternID: 1))
        XCTAssertFalse(WavetablePatternTimbre.findings(song: song).isEmpty)
        song.patterns[1].rows[0].cells[0].instrument = 0
        XCTAssertTrue(WavetablePatternTimbre.findings(song: song).isEmpty)
    }

    private func instrument() -> WavetableInstrument {
        WavetableInstrument(name: "Pattern bank", frameCount: 32, frameSize: 32,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .saw, rate: 0.3125, depthFrames: 31),
                amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.04, decay: 0.12, sustain: 0.4),
                pitchEnvelope: WavetablePitchEnvelope(isEnabled: true, startSemitones: 2, endSemitones: 0, duration: 0.1),
                timbreClock: .pattern
            ))
    }
}
