import XCTest
@testable import PaulincheIO

final class UbiquitousFileTests: XCTestCase {
    func testCoordinatedWriteAndReadRoundTripsLocalFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ubiquitous-file-tests-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }

        let payload = Data((0..<4_096).map { UInt8($0 % 251) })
        try UbiquitousFile.coordinatedWrite(payload, to: url)
        XCTAssertEqual(try UbiquitousFile.coordinatedRead(url), payload)
    }

    func testCoordinatedWriteReplacesExistingContent() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ubiquitous-file-tests-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }

        try UbiquitousFile.coordinatedWrite(Data("first".utf8), to: url)
        try UbiquitousFile.coordinatedWrite(Data("second".utf8), to: url)
        XCTAssertEqual(try UbiquitousFile.coordinatedRead(url), Data("second".utf8))
    }

    func testCoordinatedReadOfMissingFileThrows() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ubiquitous-file-tests-missing-\(UUID().uuidString).bin")
        XCTAssertThrowsError(try UbiquitousFile.coordinatedRead(url))
    }

    func testLocalFileNeverNeedsDownload() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ubiquitous-file-tests-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("local".utf8).write(to: url)

        XCTAssertFalse(UbiquitousFile.needsDownload(url))
    }
}
