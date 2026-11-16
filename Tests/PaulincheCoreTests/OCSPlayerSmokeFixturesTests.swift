import XCTest
@testable import PaulincheCore

final class OCSPlayerSmokeFixturesTests: XCTestCase {
    func testSmokeFixturesHaveStableIDsAndCompileForOCS() throws {
        let fixtures = OCSPlayerSmokeFixtures.all()

        XCTAssertEqual(fixtures.map(\.id), [
            "01-mono-pulse",
            "02-loop-sustain",
            "03-two-voice-effects",
            "04-drum-one-shots",
            "05-static-wavetable",
            "06-dense-four-trigger",
            "07-bass-lead-drums",
            "08-wavetable-arp-drums",
            "09-four-channel-groove",
            "10-wavetable-macro-quartet",
            "11-groove-swing",
            "12-vibrato-tremolo",
            "13-song-flow-jumps",
            "14-fast-rhythmic-gate",
            "15-native-note-off",
        ])

        for fixture in fixtures {
            XCTAssertEqual(fixture.song.channelCount, 4, fixture.id)
            XCTAssertFalse(fixture.song.instruments.isEmpty, fixture.id)
            XCTAssertTrue(fixture.song.patterns.contains { pattern in
                pattern.rows.contains { row in row.cells.contains { !$0.isEmpty } }
            }, fixture.id)

            let result = TargetLabCompiler.compileWithAutoFixes(song: fixture.song, profile: .amiga500OCSPAL512K)
            let package = try XCTUnwrap(result.package, fixture.id)
            XCTAssertGreaterThan(package.eventStats.noteTriggerCount, 0, fixture.id)
            XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes, fixture.id)
        }
    }

    func testSketchStarterProvidesOCSSafeInstrumentBank() throws {
        let song = OCSPlayerSmokeFixtures.sketchStarterSong()

        XCTAssertEqual(song.title, "OCS Sketch")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.patterns.first?.rows.count, 64)
        XCTAssertEqual(song.instruments.map(\.name), [
            "OCS Bass",
            "OCS Lead",
            "OCS Kick",
            "OCS Snare",
            "OCS Hat",
            "OCS Pulse WT",
        ])

        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)
        let package = try XCTUnwrap(result.package)
        XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes)
    }

    func testSynthEngineDemoSongIsMusicalAndOCSSafe() throws {
        let song = WavetableDemoSong.make()

        XCTAssertEqual(song.title, "Synth Engine Showcase")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.orders.count, 4)
        XCTAssertEqual(song.patterns.count, 4)
        XCTAssertEqual(song.instruments.count, 13)
        XCTAssertTrue(song.patterns.allSatisfy { pattern in
            pattern.rows.contains { row in row.cells.contains { !$0.isEmpty } }
        })

        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)
        let package = try XCTUnwrap(result.package)
        XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes)
        XCTAssertTrue(package.instruments.allSatisfy { $0.mode == .quantizedLiveMacro })
        XCTAssertEqual(Set(package.instruments.map(\.sourceIndex)), Set(song.instruments.indices))
    }

    func testPercussiveChipDemoSongHasContinuousArpeggiosAndIsOCSSafe() throws {
        let song = PercussiveChipDemoSong.make()

        XCTAssertEqual(song.title, "Percussive Chip Showcase")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.orders.count, 4)
        XCTAssertEqual(song.patterns.count, 4)
        XCTAssertEqual(song.instruments.count, 13)
        XCTAssertTrue(song.patterns.allSatisfy { pattern in
            pattern.rows.allSatisfy { row in
                let effect = row.cells[1].effect
                return effect?.code == "0" && effect?.argument != 0
            }
        })
        XCTAssertTrue(song.patterns.allSatisfy { pattern in
            let percussionTriggers = pattern.rows.reduce(0) { count, row in
                count + row.cells[2...3].filter { $0.note != nil }.count
            }
            return percussionTriggers >= 70
        })

        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)
        let package = try XCTUnwrap(result.package)
        XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes)
        XCTAssertTrue(package.instruments.allSatisfy {
            $0.mode == .liveMacro || $0.mode == .quantizedLiveMacro
        })
        XCTAssertEqual(Set(package.instruments.map(\.sourceIndex)), Set(song.instruments.indices))
    }
}
