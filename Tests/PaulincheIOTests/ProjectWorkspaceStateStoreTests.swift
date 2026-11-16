import Foundation
import XCTest
import PaulincheCore
@testable import PaulincheIO

final class ProjectWorkspaceStateStoreTests: XCTestCase {
    func testSavesWorkspaceStateOutsideProjectAndKeepsProjectsSeparate() throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-workspace-\(UUID().uuidString)", isDirectory: true)
        let directory = rootDirectory.appendingPathComponent("Workspace", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let firstProjectURL = rootDirectory.appendingPathComponent("First.paulinche")
        let secondProjectURL = rootDirectory.appendingPathComponent("Second.paulinche")
        let originalProjectData = Data("project data must stay untouched".utf8)
        try originalProjectData.write(to: firstProjectURL)
        let state = ProjectWorkspaceState(
            selectedPatternID: 4,
            cursor: TrackerCursor(order: 2, row: 31, channel: 3, field: .effectArgument),
            selectedInstrument: 5,
            selectedInstrumentID: UUID()
        )

        try ProjectWorkspaceStateStore.save(state, for: firstProjectURL, directory: directory)

        XCTAssertEqual(
            try ProjectWorkspaceStateStore.load(for: firstProjectURL, directory: directory),
            state
        )
        XCTAssertNil(try ProjectWorkspaceStateStore.load(for: secondProjectURL, directory: directory))
        XCTAssertEqual(try Data(contentsOf: firstProjectURL), originalProjectData)
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).count,
            1
        )
    }

    func testVideoAttachmentSurvivesWorkspaceRoundTripAndNormalization() throws {
        let video = ReferenceVideoAttachment(url: URL(fileURLWithPath: "/tmp/intro.mov"), bookmark: Data([1, 2, 3]), offsetSeconds: -2.5)
        let workspace = ProjectWorkspaceState(selectedPatternID: 0, cursor: TrackerCursor(), selectedInstrument: nil, selectedInstrumentID: nil, referenceVideo: video)
        let restored = try JSONDecoder().decode(ProjectWorkspaceState.self, from: JSONEncoder().encode(workspace))
        XCTAssertEqual(restored.normalized(for: PaulincheSong()).referenceVideo, video)
        XCTAssertEqual(video.videoTime(songSeconds: 1, duration: 10), 0)
        XCTAssertEqual(video.videoTime(songSeconds: 5, duration: 10), 2.5)
        XCTAssertEqual(video.videoTime(songSeconds: 20, duration: 10), 10)
        XCTAssertEqual(ReferenceVideoAttachment(url: video.url, offsetSeconds: .nan).offsetSeconds, 0)
    }

    func testLegacyWorkspaceWithoutVideoStillDecodes() throws {
        let workspace = ProjectWorkspaceState(selectedPatternID: 0, cursor: TrackerCursor(), selectedInstrument: nil, selectedInstrumentID: nil)
        let data = try JSONEncoder().encode(workspace)
        let restored = try JSONDecoder().decode(ProjectWorkspaceState.self, from: data)
        XCTAssertNil(restored.referenceVideo)
    }

    func testNormalizedStateResolvesPatternAndInstrumentIdentities() {
        let bass = Instrument.wavetable(WavetableInstrument(name: "Bass"))
        let lead = Instrument.wavetable(WavetableInstrument(name: "Lead"))
        let song = PaulincheSong(
            orders: [OrderEntry(patternID: 10), OrderEntry(patternID: 20)],
            patterns: [Pattern(id: 10, rowCount: 16), Pattern(id: 20, rowCount: 64)],
            instruments: [lead, bass]
        )
        let state = ProjectWorkspaceState(
            selectedPatternID: 20,
            cursor: TrackerCursor(order: 0, row: 999, channel: 3, field: .volume),
            selectedInstrument: 1,
            selectedInstrumentID: lead.id
        )

        let normalized = state.normalized(for: song)

        XCTAssertEqual(normalized.selectedPatternID, 20)
        XCTAssertEqual(normalized.cursor, TrackerCursor(order: 1, row: 63, channel: 3, field: .volume))
        XCTAssertEqual(normalized.selectedInstrument, 0)
        XCTAssertEqual(normalized.selectedInstrumentID, lead.id)
    }
}
