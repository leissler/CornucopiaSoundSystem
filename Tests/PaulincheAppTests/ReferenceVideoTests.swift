import XCTest
import AVFoundation
import PaulincheCore
import PaulincheEngine
import PaulincheIO
@testable import PaulincheApp

@MainActor
final class ReferenceVideoTests: XCTestCase {
    func testStartingSongCommitsSelectedVideoZeroWhileSeekIsPending() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-start-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try FileManager.default.copyItem(at: fixture, to: url)
        let model = PaulincheAppModel()
        defer { model.stop(); model.removeReferenceVideo() }
        model.openReferenceVideo(url: url)
        try await waitUntilReady(model.referenceVideo)
        model.chooseReferenceVideoStart()
        model.seekReferenceVideoPreview(to: 1.2)
        XCTAssertTrue(model.referenceVideo.isSeeking)
        model.performTransportCommand(.transportRunFromStart)
        XCTAssertEqual(model.referenceVideo.startSelection.zeroSeconds, 1.2, accuracy: 0.001)
        XCTAssertFalse(model.referenceVideo.startSelection.isActive)
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: url, duration: 3), 1.2)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertGreaterThanOrEqual(model.referenceVideo.player.currentTime().seconds, 1.2)
        model.stop()
        model.performTransportCommand(.transportRunFromStart)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertGreaterThanOrEqual(model.referenceVideo.player.currentTime().seconds, 1.2)
    }

    func testSetZeroUsesSelectedTargetBeforeSeekFinishes() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-pending-zero-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try FileManager.default.copyItem(at: fixture, to: url)
        let video = ReferenceVideoController()
        defer { video.remove() }
        video.attach(url: url)
        try await waitUntilReady(video)
        video.beginStartSelection()
        video.seekPreview(to: 1.2)
        XCTAssertTrue(video.isSeeking)
        XCTAssertTrue(video.savePreviewAsZero())
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: url, duration: 3), 1.2)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(video.player.currentTime().seconds, 1.2, accuracy: 0.04)
    }

    func testFailedStartSaveKeepsSelectionAndPreventsSongPlayback() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-start-error-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try FileManager.default.copyItem(at: fixture, to: url)
        let model = PaulincheAppModel()
        defer { model.stop(); model.removeReferenceVideo() }
        model.openReferenceVideo(url: url)
        try await waitUntilReady(model.referenceVideo)
        model.chooseReferenceVideoStart()
        model.seekReferenceVideoPreview(to: 1.2)
        let sidecar = ReferenceVideoCueStore.sidecarURL(for: url)
        try FileManager.default.createDirectory(at: sidecar, withIntermediateDirectories: true)
        model.performTransportCommand(.transportRunFromStart)
        XCTAssertFalse(model.playback.isPlaying)
        XCTAssertTrue(model.referenceVideo.startSelection.isActive)
        XCTAssertNotNil(model.referenceVideo.startSelection.errorMessage)
        XCTAssertEqual(model.referenceVideo.startSelection.zeroSeconds, 0)
        try FileManager.default.removeItem(at: sidecar)
        model.performTransportCommand(.transportRunFromStart)
        XCTAssertTrue(model.playback.isPlaying)
        XCTAssertFalse(model.referenceVideo.startSelection.isActive)
        XCTAssertEqual(model.referenceVideo.startSelection.zeroSeconds, 1.2, accuracy: 0.001)
    }

    func testFileDropLoadsVideoAndSavedZeroWithoutReplacingSong() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-drop-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let videoURL = directory.appendingPathComponent("intro.MP4")
        try FileManager.default.copyItem(at: fixture, to: videoURL)
        try ReferenceVideoCueStore.save(zeroSeconds: 1.2, for: videoURL, duration: 3)
        let textURL = directory.appendingPathComponent("notes.txt")
        try Data("intro notes".utf8).write(to: textURL)
        let folderURL = directory.appendingPathComponent("folder.mp4", isDirectory: true)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let model = PaulincheAppModel()
        defer { model.removeReferenceVideo() }
        model.openReferenceVideo(url: fixture)
        try await waitUntilReady(model.referenceVideo)
        model.execute(.moveCursorRows, payload: .integer(10))
        let song = model.song
        let cursor = model.cursor

        XCTAssertFalse(model.acceptReferenceVideoDrop([textURL, folderURL, URL(string: "https://example.com/intro.mp4")!]))
        XCTAssertEqual(model.referenceVideo.attachment?.url, fixture)
        XCTAssertTrue(model.acceptReferenceVideoDrop([textURL, videoURL]))
        try await waitUntilReady(model.referenceVideo)
        XCTAssertEqual(model.referenceVideo.attachment?.url.resolvingSymlinksInPath(), videoURL.resolvingSymlinksInPath())
        XCTAssertEqual(model.referenceVideo.startSelection.zeroSeconds, 1.2, accuracy: 0.04)
        XCTAssertEqual(model.song, song)
        XCTAssertEqual(model.cursor, cursor)
        XCTAssertGreaterThan(model.referenceVideo.songSeconds, 0)
    }

    func testLongGOPVideoSeeksCoalesceAndFollowTransport() async throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let video = ReferenceVideoController()
        defer { video.remove() }
        video.attach(url: url)
        for _ in 0..<500 where video.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(video.errorMessage)
        XCTAssertFalse(video.isLoading)
        XCTAssertEqual(video.duration, 3, accuracy: 0.01)

        // One keyframe at zero: these positions all require inter-frame decoding.
        for frame in 1...50 {
            video.synchronize(songSeconds: Double(frame) / 25, playing: false)
        }
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(video.player.currentTime().seconds, 2, accuracy: 0.04)
        XCTAssertEqual(video.player.rate, 0)

        video.setOffset(-1)
        video.synchronize(songSeconds: 0.5, playing: true)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(video.player.currentTime().seconds, 0, accuracy: 0.04)
        XCTAssertEqual(video.player.rate, 0)

        video.synchronize(songSeconds: 1.5, playing: true)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertGreaterThan(video.player.currentTime().seconds, 0.5)
        XCTAssertGreaterThan(video.player.rate, 0)
        video.synchronize(songSeconds: 1.8, playing: false)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(video.player.currentTime().seconds, 0.8, accuracy: 0.04)
        XCTAssertEqual(video.player.rate, 0)

        video.synchronize(songSeconds: 10, playing: true)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(video.player.rate, 0)
        video.synchronize(songSeconds: 1.25, playing: true)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertLessThan(video.player.currentTime().seconds, 1)
        XCTAssertGreaterThan(video.player.rate, 0)
    }

    func testSourceZeroSurvivesReloadAndPreviewDoesNotFollowSongCursor() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-zero-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try FileManager.default.copyItem(at: fixture, to: url)
        let original = try Data(contentsOf: url)
        let video = ReferenceVideoController()
        defer { video.remove() }
        video.attach(url: url)
        try await waitUntilReady(video)
        video.beginStartSelection()
        for frame in 1...30 { video.seekPreview(to: Double(frame) / 25, precise: false) }
        video.seekPreview(to: 1.2)
        video.synchronize(songSeconds: 0.4, playing: false)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(video.player.currentTime().seconds, 1.2, accuracy: 0.04)
        XCTAssertTrue(video.savePreviewAsZero())
        XCTAssertEqual(video.startSelection.zeroSeconds, 1.2, accuracy: 0.04)
        XCTAssertTrue(video.startSelection.isSaved)
        XCTAssertFalse(video.startSelection.isActive)
        XCTAssertEqual(try Data(contentsOf: url), original)
        video.setOffset(-0.5)
        video.synchronize(songSeconds: 0, playing: true)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(video.player.currentTime().seconds, 1.2, accuracy: 0.04)
        XCTAssertEqual(video.player.rate, 0)
        video.remove()
        video.attach(url: url)
        try await waitUntilReady(video)
        XCTAssertEqual(video.startSelection.zeroSeconds, 1.2, accuracy: 0.04)
        video.synchronize(songSeconds: 0, playing: false)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(video.player.currentTime().seconds, 1.2, accuracy: 0.04)
        video.beginStartSelection()
        video.seekPreview(to: 0.2)
        video.cancelStartSelection()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(video.startSelection.zeroSeconds, 1.2, accuracy: 0.04)
        XCTAssertTrue(video.resetZero())
        XCTAssertEqual(try ReferenceVideoCueStore.load(for: url, duration: 3), 0)
    }

    func testPreviewPlaybackAndSaveFailureKeepTheSelectionUsable() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("video-zero-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("intro.mp4")
        try FileManager.default.copyItem(at: fixture, to: url)
        let video = ReferenceVideoController()
        defer { video.remove() }
        video.attach(url: url)
        try await waitUntilReady(video)
        video.beginStartSelection()
        video.seekPreview(to: 0.5)
        try await Task.sleep(for: .milliseconds(150))
        video.togglePreviewPlayback()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertGreaterThan(video.startSelection.seconds, 0.5)
        video.togglePreviewPlayback()
        XCTAssertEqual(video.player.rate, 0)
        let sidecar = ReferenceVideoCueStore.sidecarURL(for: url)
        try FileManager.default.createDirectory(at: sidecar, withIntermediateDirectories: true)
        XCTAssertFalse(video.savePreviewAsZero())
        XCTAssertNotNil(video.startSelection.errorMessage)
        XCTAssertTrue(video.startSelection.isActive)
        XCTAssertEqual(video.startSelection.zeroSeconds, 0)
        try FileManager.default.removeItem(at: sidecar)
        XCTAssertTrue(video.savePreviewAsZero())
        XCTAssertNil(video.startSelection.errorMessage)
        XCTAssertTrue(video.startSelection.isSaved)
    }

    private func waitUntilReady(_ video: ReferenceVideoController) async throws {
        for _ in 0..<500 where video.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(video.isLoading)
        XCTAssertNil(video.errorMessage)
        for _ in 0..<100 where video.isSeeking { try await Task.sleep(for: .milliseconds(10)) }
    }

    func testAppTransportAndCursorDriveReferenceVideo() async throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let model = PaulincheAppModel()
        defer {
            model.stop()
            model.removeReferenceVideo()
            PaulinchePerformanceDiagnostics.dumpSummary(reason: "reference-video-test")
        }
        model.referenceVideo.attach(url: url)
        model.execute(.moveCursorRows, payload: .integer(10))
        let cursorTime = model.referenceVideo.songSeconds
        XCTAssertGreaterThan(cursorTime, 0)
        model.performTransportCommand(.transportRestartPosition)
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertTrue(model.playback.isPlaying)
        XCTAssertGreaterThan(model.referenceVideo.songSeconds, cursorTime)
        XCTAssertGreaterThan(model.referenceVideo.player.rate, 0)
        model.performTransportCommand(.transportPlay)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(model.playback.isPaused)
        let paused = model.referenceVideo.songSeconds
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.referenceVideo.songSeconds, paused)
        XCTAssertEqual(model.referenceVideo.player.rate, 0)
        model.execute(.cursorDown)
        XCTAssertNotEqual(model.referenceVideo.songSeconds, paused)
        model.stop()
        model.execute(.cursorDown)
        XCTAssertEqual(model.referenceVideo.player.rate, 0)
    }

    func testReferencePreviewAccountsForTempoChanges() {
        let video = ReferenceVideoController()
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0].effect = EffectCommand(code: "F", argument: 250)
        XCTAssertEqual(video.songTime(song: song, position: PlaybackPosition(order: 0, row: 10)), 0.6, accuracy: 0.001)
        song.tempo = 100
        song.patterns[0].rows[0].cells[0].effect = nil
        video.invalidateTimeline()
        XCTAssertEqual(video.songTime(song: song, position: PlaybackPosition(order: 0, row: 10)), 1.5, accuracy: 0.001)
    }

    func testMissingVideoCanBeRemovedWhileLoading() async throws {
        let video = ReferenceVideoController()
        video.attach(url: URL(fileURLWithPath: "/tmp/paulinche-missing-\(UUID()).mov"))
        for _ in 0..<50 where video.isLoading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(video.errorMessage)
        XCTAssertNotNil(video.attachment)
        video.remove()
        XCTAssertNil(video.attachment)
        XCTAssertNil(video.player.currentItem)
        XCTAssertNil(video.errorMessage)
        XCTAssertTrue(video.player.isMuted)
    }

    func testRemovingVideoCancelsPendingLoad() async throws {
        let video = ReferenceVideoController()
        video.attach(url: URL(fileURLWithPath: "/tmp/missing.mov"))
        video.remove()
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertNil(video.attachment)
        XCTAssertNil(video.player.currentItem)
        XCTAssertNil(video.errorMessage)
        XCTAssertFalse(video.isLoading)
    }
}
