import Foundation
import XCTest
import PaulincheCore
@testable import PaulincheIO

final class ProjectStoreTests: XCTestCase {
    func testSavesAndLoadsProjectFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("paulinche")
        defer { try? FileManager.default.removeItem(at: url) }

        var song = PaulincheSong(title: "Stored")
        song.instruments.append(.wavetable(WavetableEditor.generatedInstrument(name: "Lead", waveform: .saw)))

        try ProjectStore.save(song, to: url)

        XCTAssertEqual(try ProjectStore.load(from: url), song)
    }
}
