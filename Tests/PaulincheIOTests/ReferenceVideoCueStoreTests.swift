import Foundation
import XCTest
@testable import PaulincheIO

final class ReferenceVideoCueStoreTests: XCTestCase {
    func testZeroRoundTripsBesideVideoAndLeavesOriginalUntouched() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        let original = Data([0, 1, 2, 3])
        try original.write(to: url)
        XCTAssertNil(try ReferenceVideoCueStore.load(for: url, duration: 90))
        try ReferenceVideoCueStore.save(zeroSeconds: 12.75, for: url, duration: 90)
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: url, duration: 90), 12.75)
        XCTAssertEqual(try Data(contentsOf: url), original)

        // Renaming or copying both files preserves the cue without absolute paths.
        let renamed = directory.appendingPathComponent("renamed.mov")
        try FileManager.default.copyItem(at: url, to: renamed)
        try FileManager.default.copyItem(at: ReferenceVideoCueStore.sidecarURL(for: url), to: ReferenceVideoCueStore.sidecarURL(for: renamed))
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: renamed, duration: 90), 12.75)
        try ReferenceVideoCueStore.save(zeroSeconds: 0, for: renamed, duration: 90)
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: renamed, duration: 90), 0)
    }

    func testChangedVideoAndInvalidPositionsAreRejected() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try Data([1, 2, 3]).write(to: url)
        for position in [-1, 10, Double.infinity, Double.nan] {
            XCTAssertThrowsError(try ReferenceVideoCueStore.save(zeroSeconds: position, for: url, duration: 10))
        }
        try ReferenceVideoCueStore.save(zeroSeconds: 2, for: url, duration: 10)
        XCTAssertThrowsError(try ReferenceVideoCueStore.load(for: url, duration: 11)) {
            XCTAssertEqual($0 as? ReferenceVideoCueStore.StoreError, .videoChanged)
        }
        try Data([1, 2, 3, 4]).write(to: url)
        XCTAssertThrowsError(try ReferenceVideoCueStore.load(for: url, duration: 10)) {
            XCTAssertEqual($0 as? ReferenceVideoCueStore.StoreError, .videoChanged)
        }
    }

    func testFutureVersionIsNotOverwrittenByLoading() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try Data([1]).write(to: url)
        let data = Data(#"{"formatVersion":99,"sourceByteCount":1,"sourceDurationSeconds":10,"zeroSeconds":2}"#.utf8)
        let sidecar = ReferenceVideoCueStore.sidecarURL(for: url)
        try data.write(to: sidecar)
        XCTAssertThrowsError(try ReferenceVideoCueStore.load(for: url, duration: 10)) {
            XCTAssertEqual($0 as? ReferenceVideoCueStore.StoreError, .unsupportedVersion(99))
        }
        XCTAssertEqual(try Data(contentsOf: sidecar), data)
    }

    func testNegativeProjectOffsetHoldsTheChosenIntroPicture() {
        let video = ReferenceVideoAttachment(url: URL(fileURLWithPath: "/intro.mp4"), offsetSeconds: -2)
        XCTAssertEqual(video.videoTime(songSeconds: 0, duration: 60, zeroSeconds: 10), 10)
        XCTAssertEqual(video.videoTime(songSeconds: 3, duration: 60, zeroSeconds: 10), 11)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-cue-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
