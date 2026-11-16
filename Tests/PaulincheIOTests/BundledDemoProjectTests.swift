import Foundation
import PaulincheCore
import PaulincheIO
import XCTest

final class BundledDemoProjectTests: XCTestCase {
    func testVectorFlightBundleContainsTheApprovedStudyAndAllSounds() throws {
        let song = try BundledDemoProject.vectorFlight.loadSong()
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let approvedStudy = try Data(contentsOf: packageRoot.appendingPathComponent(
            "Studies/VectorFlight/Vector Flight.paulinche"
        ))

        XCTAssertEqual(try PaulincheProjectCodec.encode(song), approvedStudy)
        XCTAssertEqual(song.title, "Vector Flight - Four-Voice OCS Study")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.orders.count, 6)
        XCTAssertEqual(song.patterns.reduce(0) { $0 + $1.rows.count }, 384)
        XCTAssertEqual(song.speed, 5)
        XCTAssertEqual(song.instruments.count, 9)
        let synths = song.instruments.compactMap { instrument -> WavetableInstrument? in
            guard case let .wavetable(synth) = instrument else { return nil }
            return synth
        }
        XCTAssertEqual(synths.count, 9)
        XCTAssertEqual(synths[1].synthProgram.timbreClock, .note)
        XCTAssertTrue(synths[1].timbre.filter.isEnabled)
        XCTAssertTrue(synths[1].timbre.ringMod.isEnabled)
        XCTAssertEqual(synths[1].synthProgram.timbreSweep.loopMode, .pingPong)
        XCTAssertFalse(synths[1].synthProgram.timbreSweep.isEnabled)
        XCTAssertEqual(song.bankModulations.count, 1)
        XCTAssertEqual(song.bankModulations[0].instrumentID, synths[1].id)
        XCTAssertEqual(song.bankModulations[0].points[1].tick, 240)
        let attacks = synths.compactMap(\.attack)
        XCTAssertEqual(attacks.count, 2)
        XCTAssertTrue(attacks.allSatisfy { !$0.frames.isEmpty })
    }

    func testOpeningDemoResetsTransportSelectionsAndKeepsTheBundleReusable() throws {
        let song = try BundledDemoProject.vectorFlight.loadSong()
        var state = PaulincheAppState()
        state.cursor.row = 17
        state.playback.isPlaying = true
        state.playback.isRecording = true
        state.playback.mutedChannels = [0, 1]
        state.playback.soloedChannels = [2]
        state.selectedPatternColumn = PatternColumnSelection(channel: 2, field: .volume)

        PaulincheCommandExecutor.execute(.openDemoProject, payload: .demoSong(song), state: &state)

        XCTAssertEqual(state, PaulincheAppState(song: song, selectedInstrument: 0))
        state.song.title = "My variation"
        XCTAssertEqual(try BundledDemoProject.vectorFlight.loadSong(), song)
        XCTAssertEqual(try PaulincheProjectCodec.decode(PaulincheProjectCodec.encode(state.song)), state.song)
    }
}
