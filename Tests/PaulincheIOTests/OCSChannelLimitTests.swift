import Foundation
import PaulincheCore
import XCTest
@testable import PaulincheIO

final class OCSChannelLimitTests: XCTestCase {
    func testSevenChannelProjectRoundTripKeepsTheLastVoice() throws {
        let song = makeSong(channels: 7)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).paulinche")
        defer { try? FileManager.default.removeItem(at: output) }
        try ProjectStore.save(song, to: output)
        let loaded = try ProjectStore.load(from: output)
        XCTAssertEqual(loaded, song)
        XCTAssertEqual(loaded.patterns[0].rows[0].cells[6].note, Note(.c, octave: 3))
        XCTAssertNil(TargetLabCompiler.compileWithAutoFixes(song: loaded).package)
    }

    func testBothExportersRejectUncheckedOrMismatchedChannelCountsAndPreserveDestination() throws {
        let four = makeSong(channels: 4)
        let seven = makeSong(channels: 7)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let output = root.appendingPathComponent("existing-export")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sentinel = output.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: sentinel)

        // The unchecked compiler and manually constructed results must not
        // bypass either export boundary, even when song/package disagree.
        for (song, packageSong) in [(seven, seven), (four, seven), (seven, four)] {
            let result = TargetLabCompilationResult(
                report: TargetLabAnalyzer.analyze(song: four),
                package: TargetLabCompiler.compile(song: packageSong),
                autoFixes: [], preparedSong: song)
            let exports: [() throws -> Void] = [
                { _ = try OCSPackageExporter.export(result, to: output) },
                { _ = try OCSTestProjectExporter.export(result, to: output) }
            ]
            for export in exports {
                XCTAssertThrowsError(try export()) { error in
                    guard let error = error as? OCSPackageExporter.ExportError,
                          case let .unsupportedChannelCount(count) = error else {
                        return XCTFail("Expected a channel-count rejection, got \(error)")
                    }
                    XCTAssertEqual(count, 7)
                }
                XCTAssertEqual(try Data(contentsOf: sentinel), Data("keep".utf8))
                XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: output.path), ["keep.txt"])
                XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["existing-export"])
            }
        }
    }

    private func makeSong(channels: Int) -> PaulincheSong {
        var pattern = Pattern(id: 0, rowCount: 1, channelCount: channels)
        pattern.rows[0].cells[channels - 1] = PatternCell(note: Note(.c, octave: 3))
        return PaulincheSong(channelCount: channels, patterns: [pattern])
    }
}
