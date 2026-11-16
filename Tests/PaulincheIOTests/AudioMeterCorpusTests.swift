import Foundation
import XCTest
@testable import PaulincheCore
@testable import PaulincheEngine
@testable import PaulincheIO

final class AudioMeterCorpusTests: XCTestCase {
    func testTheFlagLoudSamplesDoNotPinMeterToTopSegment() throws {
        let fixtureURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Data/the-flag.mod")
        let song = try MODImporter.importSong(from: fixtureURL)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 8_000)
        var bins: [Int] = []

        // Sixteen seconds cover the loud opening while keeping the corpus
        // regression fast enough for the normal test suite.
        for _ in 0..<1_000 where !renderer.isFinished {
            _ = renderer.render(frames: 128)
            bins.append(contentsOf: renderer.levels.map {
                AudioMeterScale.segmentBin(forAmplitude: $0, segmentCount: 12)
            })
        }

        let activeBins = bins.filter { $0 > 0 }
        let topBinCount = activeBins.count(where: { $0 == 12 })

        XCTAssertGreaterThan(activeBins.count, 1_000)
        XCTAssertLessThan(Double(topBinCount) / Double(activeBins.count), 0.2)
        XCTAssertTrue(activeBins.contains(where: { (7...11).contains($0) }))
    }
}
