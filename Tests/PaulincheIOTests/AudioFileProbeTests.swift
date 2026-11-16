import AVFoundation
import Foundation
import XCTest
@testable import PaulincheIO

final class AudioFileProbeTests: XCTestCase {
    func testReportsDurationForAudioWithFrames() throws {
        let url = temporaryWAVURL()
        defer { try? FileManager.default.removeItem(at: url) }

        try WAVExporter.writeMonoFloatWAV(
            samples: Array(repeating: 0.25, count: 22_050),
            sampleRate: 44_100,
            to: url
        )

        let duration = try XCTUnwrap(AudioFileProbe.duration(of: url))
        XCTAssertEqual(duration, 0.5, accuracy: 0.000_001)
    }

    func testRejectsReadableWAVContainerWithoutFrames() throws {
        let url = temporaryWAVURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 48_000,
            channels: 2,
            interleaved: true
        )!
        do {
            _ = try AVAudioFile(forWriting: url, settings: format.settings)
        }

        XCTAssertNil(AudioFileProbe.duration(of: url))
    }

    func testRejectsNonAudioFile() throws {
        let url = temporaryWAVURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not audio".utf8).write(to: url)

        XCTAssertNil(AudioFileProbe.duration(of: url))
    }

    private func temporaryWAVURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("audio-probe-\(UUID().uuidString)")
            .appendingPathExtension("wav")
    }
}
