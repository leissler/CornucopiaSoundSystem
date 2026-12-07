import XCTest
import PaulincheCore
@testable import PaulincheApp

@MainActor
final class TFMXImportLifecycleTests: XCTestCase {
    private let url = URL(fileURLWithPath: "/tmp/import-lifecycle.mdat")

    private func start(_ model: PaulincheAppModel, gate: ImportGate, url: URL) async throws -> Task<Void, Never> {
        model.tfmxSongLoader = { try await gate.load($0) }
        model.importTFMX(from: url)
        let task = try XCTUnwrap(model.tfmxImportTask)
        await gate.waitForStart(url)
        return task
    }

    func testNewProjectRejectsLateConversion() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let task = try await start(model, gate: gate, url: url)
        model.newProject()
        let replacement = model.state.song
        let status = model.statusMessage
        await gate.finish(url, title: "Stale")
        await task.value
        XCTAssertEqual(model.state.song, replacement)
        XCTAssertEqual(model.statusMessage, status)
    }

    func testOpeningMODRejectsLateConversion() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let task = try await start(model, gate: gate, url: url)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        model.importMOD(from: root.appendingPathComponent("Examples/Modules/bo_traps.mod"))
        let replacement = model.state.song
        XCTAssertEqual(replacement.title, "b.o.traps")
        await gate.finish(url, title: "Stale")
        await task.value
        XCTAssertEqual(model.state.song, replacement)
    }

    func testEditsAndUndoSurviveConversionCompletion() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let task = try await start(model, gate: gate, url: url)
        let originalTempo = model.state.song.tempo
        model.setSongTempo(originalTempo + 1)
        let edited = model.state.song
        await gate.finish(url, title: "Stale")
        await task.value
        XCTAssertEqual(model.state.song, edited)
        XCTAssertTrue(model.isDocumentEdited)
        model.undo()
        XCTAssertEqual(model.state.song.tempo, originalTempo)
    }

    func testLatestImportOwnsCompletion() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let first = try await start(model, gate: gate, url: url)
        let secondURL = URL(fileURLWithPath: "/tmp/import-lifecycle-second.mdat")
        let second = try await start(model, gate: gate, url: secondURL)
        await gate.finish(url, title: "Stale")
        await first.value
        XCTAssertNotNil(model.tfmxImportTask)
        XCTAssertNotEqual(model.state.song.title, "Stale")
        await gate.finish(secondURL, title: "Latest")
        await second.value
        XCTAssertEqual(model.state.song.title, "Latest")
        XCTAssertNil(model.tfmxImportTask)
    }

    func testEditThenUndoStillRejectsConversionAndPreservesRedo() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let task = try await start(model, gate: gate, url: url)
        let original = model.state.song
        model.setSongTempo(original.tempo + 1)
        model.undo()
        XCTAssertEqual(model.state.song, original)
        await gate.finish(url, title: "Stale")
        await task.value
        XCTAssertEqual(model.state.song, original)
        model.redo()
        XCTAssertEqual(model.state.song.tempo, original.tempo + 1)
    }

    func testUnchangedSongAcceptsConversion() async throws {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let gate = ImportGate()
        let task = try await start(model, gate: gate, url: url)
        await gate.finish(url, title: "Imported")
        await task.value
        XCTAssertEqual(model.state.song.title, "Imported")
        XCTAssertFalse(model.isDocumentEdited)
    }
}

private actor ImportGate {
    private var requests: [URL: CheckedContinuation<PaulincheSong, Error>] = [:]
    private var observers: [URL: CheckedContinuation<Void, Never>] = [:]

    func load(_ url: URL) async throws -> PaulincheSong {
        try await withCheckedThrowingContinuation { continuation in
            requests[url] = continuation
            observers.removeValue(forKey: url)?.resume()
        }
    }

    func waitForStart(_ url: URL) async {
        if requests[url] != nil { return }
        await withCheckedContinuation { observers[url] = $0 }
    }

    func finish(_ url: URL, title: String) {
        requests.removeValue(forKey: url)?.resume(returning: PaulincheSong(title: title))
    }
}
