import Foundation
import XCTest
@testable import PaulincheCore

final class SongBankModulationTests: XCTestCase {
    func testLinearHoldLoopAndNormalization() throws {
        let id = UUID()
        let track = SongBankModulation(instrumentID: id, points: [
            .init(tick: 20, position: 1, hold: true), .init(tick: -4, position: -1),
            .init(tick: 40, position: 0), .init(tick: 20, position: 0.8, hold: true)
        ], loopStartTick: 20)
        XCTAssertEqual(track.points.map(\.tick), [0, 20, 40])
        XCTAssertEqual(track.position(atTick: 10), 0.4)
        XCTAssertEqual(track.position(atTick: 30), 0.8)
        XCTAssertEqual(track.position(atTick: 40), 0.8)
        XCTAssertEqual(track.position(atTick: 80), 0.8)
        XCTAssertEqual(try JSONDecoder().decode(SongBankModulation.self, from: JSONEncoder().encode(track)), track)
        var disabled = track
        disabled.isEnabled = false
        XCTAssertNil(disabled.position(atTick: 10))
    }

    func testSongCodecCompatibilityAndUndoableCommand() throws {
        var state = PaulincheAppState()
        let instrument = WavetableInstrument(name: "Ride", frameCount: 8)
        state.song.instruments = [.wavetable(instrument)]
        let old = try JSONEncoder().encode(state.song)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("bankModulations"))
        XCTAssertTrue(try JSONDecoder().decode(PaulincheSong.self, from: old).bankModulations.isEmpty)
        let ride = SongBankModulation(instrumentID: instrument.id, points: [.init(tick: 0, position: 0), .init(tick: 100, position: 1)])
        PaulincheCommandExecutor.execute(.setSongBankModulation, payload: .songBankModulation(ride), state: &state)
        XCTAssertEqual(state.song.bankModulations, [ride])
        var disabled = ride
        disabled.isEnabled = false
        PaulincheCommandExecutor.execute(.setSongBankModulation, payload: .songBankModulation(disabled), state: &state)
        XCTAssertEqual(state.song.bankModulations, [disabled])
        XCTAssertEqual(try JSONDecoder().decode(PaulincheSong.self, from: JSONEncoder().encode(state.song)), state.song)
        state.selectedInstrument = 0
        PaulincheCommandExecutor.execute(.deleteSelectedInstrument, state: &state)
        XCTAssertTrue(state.song.bankModulations.isEmpty, "Deleting an instrument removes its song track")
    }

    func testRepeatedOrdersKeepGlobalGrooveAndStaticBankFollowsAcrossNotes() {
        let wave = WavetableInstrument(name: "Static bank", frameCount: 8, frameSize: 32)
        var pattern = Pattern(id: 0, rowCount: 16)
        pattern.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 48)
        pattern.rows[8].cells[0] = PatternCell(note: Note(.e, octave: 3))
        let track = SongBankModulation(instrumentID: wave.id, points: [.init(tick: 0, position: 0), .init(tick: 192, position: 1)])
        let song = PaulincheSong(speed: 4, groove: [3, 4, 5],
            orders: [OrderEntry(patternID: 0, repeatCount: 2), OrderEntry(patternID: 0)],
            patterns: [pattern], instruments: [.wavetable(wave)], bankModulations: [track])
        let plan = SongBankModulationPlan(song: song)
        XCTAssertEqual(plan.totalTicks, 192)
        XCTAssertEqual(plan.tick(order: 0, repetition: 1, row: 0), 63)
        XCTAssertEqual(plan.tick(order: 1, row: 0), 127)
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: song)
        XCTAssertEqual(trace.ticks.count, 192)
        for (index, tick) in trace.ticks.enumerated() {
            XCTAssertEqual(tick.channels[0].frameByteOffset, UInt16(plan.frameIndex(instrument: .wavetable(wave), atTick: index)! * 32))
        }
        XCTAssertTrue(SongBankModulationPlan.findings(song: song).isEmpty)
    }

    func testUnsupportedFlowIsReportedAndMemoryIncludesTimeline() {
        let wave = WavetableInstrument(name: "Bank", frameCount: 8)
        var song = PaulincheSong(instruments: [.wavetable(wave)], bankModulations: [
            SongBankModulation(instrumentID: wave.id, points: [.init(tick: 0, position: 0)])
        ])
        XCTAssertEqual(SongBankModulationPlan.exportBytes(song: song), 64 * 6 * 8 + 64 * 4 + 4)
        song.patterns[0].rows[0].cells[0].effect = EffectCommand(code: "B", argument: 0)
        XCTAssertFalse(SongBankModulationPlan.findings(song: song).isEmpty)
    }
}
