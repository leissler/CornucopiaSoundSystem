import XCTest
import PaulincheControl
@testable import PaulincheCompleteControlAdapter

/// The adapter merges not-yet-delivered encoder rotation instead of queueing
/// one main-actor hop per step, so a congested main actor never builds a
/// backlog of stale steps and a direction reversal cancels them numerically.
final class EncoderDeltaCoalescingTests: XCTestCase {
    private final class SinkRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var deltas: [Int] = []
        let firstEventGate = DispatchSemaphore(value: 0)
        let firstEventSeen = DispatchSemaphore(value: 0)

        func record(_ event: ControlSurfaceEvent) {
            guard case let .encoder(_, delta) = event else { return }
            lock.lock()
            let isFirst = deltas.isEmpty
            deltas.append(delta)
            lock.unlock()
            if isFirst {
                firstEventSeen.signal()
                firstEventGate.wait()
            }
        }

        var snapshot: [Int] {
            lock.lock()
            defer { lock.unlock() }
            return deltas
        }
    }

    func testRotationCoalescesWhileTheMainActorIsBusy() async {
        let recorder = SinkRecorder()
        let adapter = CompleteControlSurfaceAdapter(renderer: nil) { event in
            recorder.record(event)
        }

        adapter.sendEventForTesting(.encoder(index: 1, delta: 1))
        // The first step is now executing on the (blocked) main actor —
        // exactly the moment a fast turn keeps producing further steps.
        XCTAssertEqual(recorder.firstEventSeen.wait(timeout: .now() + 2), .success)
        for _ in 0..<39 {
            adapter.sendEventForTesting(.encoder(index: 1, delta: 1))
        }
        for _ in 0..<12 {
            adapter.sendEventForTesting(.encoder(index: 1, delta: -1))
        }
        recorder.firstEventGate.signal()
        await MainActor.run {}

        let deltas = recorder.snapshot
        XCTAssertEqual(deltas.reduce(0, +), 28, "the numeric sum of the turn must be preserved exactly")
        XCTAssertEqual(deltas, [1, 27], "steps behind the busy main actor merge into one summed delivery")
    }

    func testOppositeRotationCancelsCompletely() async {
        let recorder = SinkRecorder()
        let adapter = CompleteControlSurfaceAdapter(renderer: nil) { event in
            recorder.record(event)
        }

        adapter.sendEventForTesting(.encoder(index: 2, delta: 4))
        XCTAssertEqual(recorder.firstEventSeen.wait(timeout: .now() + 2), .success)
        adapter.sendEventForTesting(.encoder(index: 2, delta: 3))
        adapter.sendEventForTesting(.encoder(index: 2, delta: -3))
        recorder.firstEventGate.signal()
        await MainActor.run {}

        XCTAssertEqual(recorder.snapshot, [4], "a reversal cancels undelivered steps instead of replaying them")
    }
}
