import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class RealtimePlaybackEngineTests: XCTestCase {
    func testDefaultMasterGainRestoresTheNominalPaulaStereoHeadroom() {
        XCTAssertEqual(RealtimePlaybackEngine.defaultMasterGain, 2)
    }

    func testMasterGainSoftClipIsTransparentBelowKneeAndBounded() {
        // Normal levels pass through untouched.
        XCTAssertEqual(RealtimePlaybackEngine.softClip(0.5), 0.5, accuracy: 1e-6)
        XCTAssertEqual(RealtimePlaybackEngine.softClip(-0.5), -0.5, accuracy: 1e-6)

        // Soft, not hard: a signal at unity is rounded below 1 (a hard clip would
        // leave it at exactly 1).
        XCTAssertLessThan(RealtimePlaybackEngine.softClip(1), 1)

        // Driven hard it stays bounded to ±1.
        XCTAssertLessThanOrEqual(RealtimePlaybackEngine.softClip(5), 1)
        XCTAssertGreaterThan(RealtimePlaybackEngine.softClip(5), 0.9)
        XCTAssertGreaterThanOrEqual(RealtimePlaybackEngine.softClip(-5), -1)

        // Monotonic across the knee.
        XCTAssertGreaterThan(RealtimePlaybackEngine.softClip(0.95), RealtimePlaybackEngine.softClip(0.85))
    }

    func testClampedMasterGainStaysInRange() {
        XCTAssertEqual(RealtimePlaybackEngine.clampedMasterGain(0.2), 1)
        XCTAssertEqual(RealtimePlaybackEngine.clampedMasterGain(100), 8)
        XCTAssertEqual(RealtimePlaybackEngine.clampedMasterGain(3), 3)
    }

    func testPauseRetainsRendererPositionAndResumeContinues() async throws {
        let engine = RealtimePlaybackEngine()
        defer { engine.stop() }
        try engine.play(song: PaulincheSong(), loopMode: .arrangement)
        try await Task.sleep(for: .milliseconds(80))

        XCTAssertTrue(engine.pause())
        XCTAssertTrue(engine.isPaused)
        XCTAssertFalse(engine.isPlaying)

        // Let the buffer that was already in flight when pause was requested
        // finish, then verify that subsequent render cycles do not advance.
        try await Task.sleep(for: .milliseconds(40))
        let paused = engine.currentSnapshot()
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(engine.currentSnapshot().position, paused.position)
        XCTAssertEqual(engine.currentSnapshot().rowProgress, paused.rowProgress, accuracy: 1e-9)
        XCTAssertEqual(engine.currentSnapshot().referenceElapsedSeconds, paused.referenceElapsedSeconds, accuracy: 1e-9)

        XCTAssertTrue(try engine.resume())
        XCTAssertFalse(engine.isPaused)
        try await Task.sleep(for: .milliseconds(80))
        let resumed = engine.currentSnapshot()
        XCTAssertTrue(resumed.position != paused.position || resumed.rowProgress != paused.rowProgress)
    }

    func testPlayPublishesRequestedStartRow() throws {
        let engine = RealtimePlaybackEngine()
        defer { engine.stop() }

        try engine.play(song: PaulincheSong(), startRow: 17)

        XCTAssertEqual(engine.currentSnapshot().position, PlaybackPosition(order: 0, row: 17))
    }

    func testCountInRendererEndsOnExactSongHandoffSample() {
        let countIn = RealtimeCountInRenderer(sampleRate: 1_000, beatSeconds: 1, beats: 4)

        for _ in 0..<4_000 {
            XCTAssertNotNil(countIn.nextSample())
        }

        XCTAssertFalse(countIn.isActive)
        XCTAssertNil(countIn.nextSample())
    }

    func testRealtimeEngineHoldsSongPositionDuringCountInThenAdvances() async throws {
        let engine = RealtimePlaybackEngine()
        defer { engine.stop() }

        try engine.play(song: PaulincheSong(), startRow: 9, countInBeats: 1)
        try await Task.sleep(for: .milliseconds(60))

        let duringCountIn = engine.currentSnapshot()
        XCTAssertTrue(duringCountIn.isCountingIn)
        XCTAssertTrue(engine.isCountingIn)
        XCTAssertFalse(engine.isPlaying)
        XCTAssertEqual(duringCountIn.position, PlaybackPosition(order: 0, row: 9))
        XCTAssertEqual(duringCountIn.referenceOrigin, PlaybackPosition(order: 0, row: 9))
        XCTAssertEqual(duringCountIn.referenceElapsedSeconds, 0)

        // Default tempo is 125 BPM, so one beat lasts 480 ms.
        try await Task.sleep(for: .milliseconds(500))

        let afterCountIn = engine.currentSnapshot()
        XCTAssertFalse(afterCountIn.isCountingIn)
        XCTAssertFalse(engine.isCountingIn)
        XCTAssertTrue(engine.isPlaying)
        XCTAssertTrue(
            afterCountIn.position != duringCountIn.position
                || afterCountIn.rowProgress > duringCountIn.rowProgress
        )
    }

    func testStoppingWhileWaveformSnapshotsAreConsumedIsSafe() async throws {
        let engine = RealtimePlaybackEngine()
        defer { engine.stop() }
        try engine.play(song: PaulincheSong(), loopMode: .arrangement)

        let consumer = Task.detached {
            for _ in 0..<500 {
                _ = engine.consumeWaveformSnapshot(frameCount: 512)
                await Task.yield()
            }
        }

        for _ in 0..<50 {
            engine.stop()
            try engine.play(song: PaulincheSong(), loopMode: .arrangement)
            await Task.yield()
        }

        await consumer.value
        engine.stop()
        XCTAssertTrue(engine.consumeWaveformSnapshot(frameCount: 512).isEmpty)
    }
}
