import Observation
import XCTest
@testable import PaulincheControl

@MainActor
final class SurfaceProjectionSchedulerTests: XCTestCase {
    @MainActor
    @Observable
    final class Model {
        var value = 0
        var unrelated = 0
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return condition()
    }

    func testStartRendersOnceAndTracksDependencies() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            rendered.append(model.value)
        }
        scheduler.start()
        XCTAssertEqual(rendered, [0])

        model.value = 7
        let sawFollowUp = await waitUntil { rendered.last == 7 }
        XCTAssertTrue(sawFollowUp)
        scheduler.stop()
    }

    func testBurstWithinOneTurnCoalescesIntoOneFollowUpPass() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            rendered.append(model.value)
        }
        scheduler.start()

        // Same-turn burst: exactly one follow-up pass, carrying the final
        // value — never an intermediate one (the willSet trap).
        model.value = 1
        model.value = 2
        model.value = 3
        let sawFollowUp = await waitUntil { rendered.count >= 2 }
        XCTAssertTrue(sawFollowUp)
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(rendered, [0, 3])
        scheduler.stop()
    }

    func testFinalStateAlwaysRendersAcrossThrottledBursts() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(5)) {
            rendered.append(model.value)
        }
        scheduler.start()

        for step in 1...20 {
            model.value = step
            try? await Task.sleep(for: .milliseconds(1))
        }
        let sawFinal = await waitUntil { rendered.last == 20 }
        XCTAssertTrue(sawFinal, "trailing edge must deliver the final state")
        XCTAssertLessThan(rendered.count, 22, "throttle window must coalesce the burst")
        scheduler.stop()
    }

    func testUntrackedPropertyDoesNotTriggerAPass() async {
        let model = Model()
        var passes = 0
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            _ = model.value
            passes += 1
        }
        scheduler.start()
        XCTAssertEqual(passes, 1)

        model.unrelated = 99
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(passes, 1, "a property the render never reads must not schedule work")
        scheduler.stop()
    }

    func testFlushNowRendersSynchronouslyAndKeepsTrackingArmed() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(50)) {
            rendered.append(model.value)
        }
        scheduler.start()

        model.value = 1
        scheduler.flushNow()
        XCTAssertEqual(rendered.last, 1, "flushNow must render in the same turn")

        // Tracking survives the flush: a later change still drives a pass.
        model.value = 2
        let sawLaterChange = await waitUntil { rendered.last == 2 }
        XCTAssertTrue(sawLaterChange)
        scheduler.stop()
    }

    /// The jank regression from the first bench round: a synchronous flush in
    /// the mutation's own turn must CONSUME the change — the onChange hop that
    /// lands afterwards may not buy a second (equality-doomed) render pass.
    func testFlushInMutationTurnPreventsTheFollowUpPass() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            rendered.append(model.value)
        }
        scheduler.start()

        // 60 Hz-style loop: mutate + flush synchronously, like playback
        // telemetry and the preview playhead do.
        for step in 1...5 {
            model.value = step
            scheduler.flushNow()
        }
        XCTAssertEqual(rendered, [0, 1, 2, 3, 4, 5])

        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(rendered, [0, 1, 2, 3, 4, 5], "sync-covered changes must not schedule bridge passes")
        scheduler.stop()
    }

    func testHasPendingWorkIsVisibleImmediatelyAfterAMutation() {
        let model = Model()
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            _ = model.value
        }
        scheduler.start()
        XCTAssertFalse(scheduler.hasPendingWork)

        // Probes ask in the same turn as the mutation — before the scheduler's
        // hop onto the next turn has landed.
        model.value = 5
        XCTAssertTrue(scheduler.hasPendingWork)
        scheduler.stop()
    }

    func testStopCancelsPendingWork() async {
        let model = Model()
        var rendered: [Int] = []
        let scheduler = SurfaceProjectionScheduler(window: .milliseconds(2)) {
            rendered.append(model.value)
        }
        scheduler.start()

        model.value = 1
        scheduler.stop()
        try? await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(rendered, [0], "no pass may run after stop()")
        XCTAssertFalse(scheduler.hasPendingWork)
    }
}
