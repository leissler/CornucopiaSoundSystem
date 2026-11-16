import Foundation
import Observation
import Synchronization

/// Drives a render function from `@Observable` state the way SwiftUI drives a
/// view body: one tracked render pass registers every dependency, any change
/// schedules exactly one follow-up pass, and passes are throttled to a
/// display window with a trailing edge so the final state always renders.
///
/// Correctness rests on two rules the caller must uphold:
/// - Every input the render function depends on is read *inside* the render
///   pass and is `@Observable`-tracked state, mutated on the MainActor.
/// - The render function itself never mutates state it reads.
///
/// `onChange` deliberately never renders synchronously: Observation fires it
/// on **willSet**, so a synchronous render would read the value being
/// replaced. Scheduling onto the next MainActor turn also coalesces every
/// mutation burst of the current turn into a single pass for free.
@MainActor
public final class SurfaceProjectionScheduler {
    private let window: ContinuousClock.Duration
    private let render: () -> Void
    /// Schedule→render latency of coalesced passes, for perf accounting.
    private let onScheduledLatency: ((ContinuousClock.Duration) -> Void)?

    private let clock = ContinuousClock()
    private var isStarted = false
    private var isRefreshScheduled = false
    private var pendingTask: Task<Void, Never>?
    private var pendingSince: ContinuousClock.Instant?
    private var lastRenderInstant: ContinuousClock.Instant?
    public private(set) var renderPassCount = 0

    /// Set synchronously inside `onChange` (willSet time), cleared when the
    /// hop onto the next turn lands. Bridges the window in which a change has
    /// fired but `isRefreshScheduled` is not yet true — probes asking "is the
    /// bridge on it?" in the same turn as the mutation would otherwise see a
    /// false miss.
    private nonisolated let changeSeen = Atomic<Bool>(false)

    public var hasPendingWork: Bool {
        isRefreshScheduled || changeSeen.load(ordering: .acquiring)
    }

    public init(
        window: ContinuousClock.Duration = .milliseconds(16),
        onScheduledLatency: ((ContinuousClock.Duration) -> Void)? = nil,
        render: @escaping () -> Void
    ) {
        self.window = window
        self.onScheduledLatency = onScheduledLatency
        self.render = render
    }

    /// Begins driving: performs one tracked pass immediately and re-arms
    /// after every subsequent pass.
    public func start() {
        guard !isStarted else { return }
        isStarted = true
        renderTracked()
    }

    public func stop() {
        isStarted = false
        pendingTask?.cancel()
        pendingTask = nil
        isRefreshScheduled = false
        pendingSince = nil
        changeSeen.store(false, ordering: .releasing)
    }

    /// Renders synchronously right now and re-arms — the hardware event
    /// funnel and deliberate flush points use this so their latency stays
    /// exactly what a manual synchronous refresh gave them.
    public func flushNow() {
        guard isStarted else { return }
        pendingTask?.cancel()
        pendingTask = nil
        isRefreshScheduled = false
        pendingSince = nil
        lastRenderInstant = clock.now
        renderTracked()
    }

    private func renderTracked() {
        guard isStarted else { return }
        // Every pass renders the newest state, so any outstanding change is
        // covered the moment we run — regardless of whether start(),
        // flushNow(), or the scheduled task got us here.
        changeSeen.store(false, ordering: .releasing)
        renderPassCount += 1
        withObservationTracking {
            render()
        } onChange: { [weak self] in
            guard let self else { return }
            self.changeSeen.store(true, ordering: .releasing)
            Task { @MainActor [weak self] in
                self?.scheduleRefresh()
            }
        }
    }

    private func scheduleRefresh() {
        guard isStarted else {
            changeSeen.store(false, ordering: .releasing)
            return
        }
        guard !isRefreshScheduled else { return }
        // The hop from onChange lands one turn after the mutation. When a
        // synchronous flushNow already rendered that change in the mutation's
        // own turn (playback telemetry, preview playhead, hardware events do
        // this at up to 60 Hz), there is nothing left to do — without this
        // consume, every sync-covered change would still buy a full scene
        // build 16 ms later just to hit the equality gate.
        guard changeSeen.exchange(false, ordering: .acquiringAndReleasing) else { return }
        isRefreshScheduled = true
        let now = clock.now
        pendingSince = now
        let earliest = lastRenderInstant.map { $0.advanced(by: window) } ?? now
        let delay = now < earliest ? now.duration(to: earliest) : .zero
        pendingTask = Task { @MainActor [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard let self, !Task.isCancelled else { return }
            self.pendingTask = nil
            self.isRefreshScheduled = false
            if let pendingSince = self.pendingSince {
                self.onScheduledLatency?(pendingSince.duration(to: self.clock.now))
                self.pendingSince = nil
            }
            self.lastRenderInstant = self.clock.now
            self.renderTracked()
        }
    }
}
