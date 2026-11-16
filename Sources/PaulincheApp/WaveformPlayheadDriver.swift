import Foundation
import PaulincheEngine

enum WaveformPlayheadDriver {
    /// Audition-engine variant: polls segmented playhead telemetry. A
    /// `pending` poll (noteOn not yet consumed by the render thread) keeps
    /// the last published value on screen instead of flashing a stale one.
    @discardableResult
    static func start(
        interval: Duration = .milliseconds(16),
        progressEpsilon: Double = 0.0005,
        poll: @escaping @Sendable () -> AuditionPlayheadPoll,
        publish: @escaping @MainActor @Sendable (AuditionPlayhead) -> Bool,
        onFinish: @escaping @MainActor @Sendable () -> Void = {}
    ) -> Task<Void, Never> {
        Task.detached(priority: .userInitiated) {
            var lastPublished: AuditionPlayhead?
            var finishedNaturally = false

            polling: while !Task.isCancelled {
                switch poll() {
                    case .finished:
                        finishedNaturally = true
                        break polling
                    case .pending:
                        break
                    case let .active(playhead):
                        let segmentChanged = lastPublished?.segment != playhead.segment
                        if segmentChanged
                            || shouldPublish(playhead.progress, after: lastPublished?.progress, epsilon: progressEpsilon)
                        {
                            lastPublished = playhead
                            let shouldContinue = await publish(playhead)
                            if !shouldContinue {
                                break polling
                            }
                        }
                }

                try? await Task.sleep(for: interval)
            }

            if finishedNaturally, !Task.isCancelled {
                await onFinish()
            }
        }
    }

    @discardableResult
    static func start(
        interval: Duration = .milliseconds(16),
        progressEpsilon: Double = 0.0005,
        progress: @escaping @Sendable () -> Double?,
        publish: @escaping @MainActor @Sendable (Double) -> Bool,
        onFinish: @escaping @MainActor @Sendable () -> Void = {}
    ) -> Task<Void, Never> {
        Task.detached(priority: .userInitiated) {
            var lastPublished: Double?
            var finishedNaturally = false

            while !Task.isCancelled {
                guard let currentProgress = progress() else {
                    finishedNaturally = true
                    break
                }

                let clampedProgress = min(1, max(0, currentProgress))
                if shouldPublish(clampedProgress, after: lastPublished, epsilon: progressEpsilon) {
                    lastPublished = clampedProgress
                    let shouldContinue = await publish(clampedProgress)
                    if !shouldContinue {
                        break
                    }
                }

                try? await Task.sleep(for: interval)
            }

            if finishedNaturally, !Task.isCancelled {
                await onFinish()
            }
        }
    }

    static func elapsedSeconds(since start: ContinuousClock.Instant) -> TimeInterval {
        let elapsed = start.duration(to: ContinuousClock.now)
        return Double(elapsed.components.seconds)
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000_000
    }

    private static func shouldPublish(_ progress: Double, after previousProgress: Double?, epsilon: Double) -> Bool {
        guard let previousProgress else { return true }
        return abs(progress - previousProgress) >= epsilon
            || progress <= 0
            || progress >= 1
            || progress < previousProgress
    }
}
