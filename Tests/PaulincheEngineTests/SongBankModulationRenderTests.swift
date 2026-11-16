import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class SongBankModulationRenderTests: XCTestCase {
    private func fixture() -> PaulincheSong {
        var wave = WavetableInstrument(name: "Audible bank", frameCount: 8, frameSize: 32)
        wave.frames = (0..<8).flatMap { frame in Array(repeating: Float(Double(frame) / 3.5 - 1), count: 32) }
        var pattern = Pattern(id: 0, rowCount: 16)
        for row in [0, 3, 8, 11] {
            pattern.rows[row].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: row == 0 ? 0 : nil, volume: 48)
        }
        return PaulincheSong(speed: 4, groove: [3, 4, 5],
            orders: [OrderEntry(patternID: 0, repeatCount: 2), OrderEntry(patternID: 0)],
            patterns: [pattern], instruments: [.wavetable(wave)], bankModulations: [
                .init(instrumentID: wave.id, points: [.init(tick: 0, position: 0), .init(tick: 192, position: 1)])
            ])
    }

    func testRealtimeOfflineParityAcrossRepeatedOrdersAndNoteOnlyTriggers() {
        let song = fixture()
        let offline = OfflineRenderer.render(song: song, options: .init(sampleRate: 2000, maxSeconds: 4))
        let realtime = RealtimeSongRenderer(song: song, sampleRate: 2000).render(frames: offline.count)
        XCTAssertEqual(realtime, offline)
        XCTAssertLessThan(realtime[100], 0)
        XCTAssertGreaterThan(realtime[7000], 0)
    }

    func testSeekUsesAbsoluteTimelineAndDisablingTrackClearsOverride() {
        var song = fixture()
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 2000, startOrder: 1)
        XCTAssertGreaterThan(renderer.render(frames: 100).reduce(0, +), 0)
        song.bankModulations = []
        renderer.updateSong(song)
        // Once the current Paula cycle latches, the ordinary static bank is negative.
        let disabled = renderer.render(frames: 200)
        XCTAssertLessThan(disabled.suffix(100).reduce(0, +), 0)
    }

    func testArrangementLoopReturnsToBeginningOfMotion() {
        let song = fixture()
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 2000, loopMode: .arrangement)
        let rendered = renderer.render(frames: 192 * 40 + 200)
        XCTAssertGreaterThan(rendered[7500], 0)
        XCTAssertLessThan(rendered[7800], 0)
    }
}
