import XCTest
import PaulincheCore
import PaulincheEngine
@testable import PaulincheIO

/// Imports the example modules shipped with the repository and renders each
/// one, guarding that real-world files both parse and produce audible output.
final class ModuleFixturePlaybackTests: XCTestCase {
    private struct Fixture {
        let file: String
        let format: Format
        let expectedTitle: String

        enum Format { case mod, xm }
    }

    private let fixtures: [Fixture] = [
        Fixture(file: "Examples/Modules/bo_traps.mod", format: .mod, expectedTitle: "b.o.traps"),
        Fixture(file: "Examples/Modules/beyond.mod", format: .mod, expectedTitle: "beyond heaven"),
        Fixture(file: "Examples/Modules/christin.mod", format: .mod, expectedTitle: "christina"),
        Fixture(file: "Examples/Modules/elecdanc.mod", format: .mod, expectedTitle: "elecdance"),
        Fixture(file: "Examples/Modules/techclub.mod", format: .mod, expectedTitle: "techno-club"),
        Fixture(file: "Tests/Data/the-flag.mod", format: .mod, expectedTitle: "the-flag"),
    ]

    func testImportsAndRendersModuleFixtures() throws {
        for fixture in fixtures {
            let url = fixtureURL(fixture.file)
            let song: PaulincheSong
            switch fixture.format {
                case .mod:
                    song = try MODImporter.importSong(from: url)
                case .xm:
                    song = try XMImporter.importSong(from: url)
            }

            XCTAssertEqual(song.title, fixture.expectedTitle, "title for \(fixture.file)")
            XCTAssertGreaterThan(song.patterns.count, 0, "patterns for \(fixture.file)")
            XCTAssertGreaterThan(song.instruments.count, 0, "instruments for \(fixture.file)")
            XCTAssertGreaterThan(song.channelCount, 0, "channels for \(fixture.file)")

            let audio = OfflineRenderer.render(
                song: song,
                options: OfflineRenderOptions(sampleRate: 8_000, maxSeconds: 12)
            )
            XCTAssertFalse(audio.isEmpty, "rendered audio for \(fixture.file)")
            XCTAssertTrue(audio.contains { abs($0) > 0.02 }, "audible output for \(fixture.file)")
        }
    }

    private func fixtureURL(_ repositoryPath: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(repositoryPath)
    }
}
