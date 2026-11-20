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

    func testGlassTidePlaysEveryVoiceFromWindowBanks() throws {
        let song = try BundledDemoProject.glassTide.loadSong()
        let synths = song.instruments.compactMap { instrument -> WavetableInstrument? in
            guard case let .wavetable(synth) = instrument else { return nil }
            return synth
        }

        XCTAssertEqual(synths.count, song.instruments.count)
        XCTAssertTrue(synths.allSatisfy { $0.windowBank != nil })
        XCTAssertTrue(synths.contains { $0.frameCount > WavetableInstrument.maxFrameCount })
        let arp = try XCTUnwrap(synths.first { $0.name == "Glass Arp" })
        let layout = OCSWavetableAdapter.layout(for: arp, maximumEffectiveSampleRate: nil, profile: .amiga500OCSPAL512K)
        XCTAssertNotNil(layout.frameOffsets, "overlapping arp windows ship as one shared span")
        XCTAssertFalse(TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K).findings.contains { $0.severity == .error })
    }

    func testTiedLinesContrastsRetriggersWithTies() throws {
        let song = try BundledDemoProject.tiedLines.loadSong()
        func cells(_ order: Int, channel: Int) -> [PatternCell] {
            let pattern = song.patterns.first { $0.id == song.orders[order].patternID }!
            return pattern.rows.map { $0.cells[channel] }.filter { $0.note != nil }
        }

        XCTAssertTrue(cells(0, channel: 0).allSatisfy { $0.effect == nil }, "the opening line retriggers every note")
        XCTAssertEqual(cells(1, channel: 0).filter { $0.effect?.isLegato == true }.count, 63, "only the first note of the pattern retriggers")
        XCTAssertTrue(cells(2, channel: 1).contains { $0.effect?.code == EffectCommand.preciseTonePortamentoCode })
        XCTAssertTrue(cells(2, channel: 2).dropFirst().allSatisfy { $0.effect?.isLegato == true })
        XCTAssertFalse(TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K).findings.contains { $0.severity == .error })
    }
}
