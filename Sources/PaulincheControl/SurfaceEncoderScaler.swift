import Foundation

/// Velocity-sensitive scaling for the high-resolution MK2 rotaries, mirroring the
/// tuned feel of CompleteControl's `MK2EncoderScaler`: the base increment is
/// range-relative — a slow full sweep takes about 900 encoder counts regardless of
/// the target range — and short inter-report intervals accelerate it (3× under
/// 90 ms, 5× under 35 ms). Lives here (not in the adapter) because Paulinche must
/// stay buildable without the CompleteControl package, and only the app knows each
/// parameter's span.
public struct SurfaceEncoderScaler: Sendable {
    private var lastTurnNanos = [UInt64](repeating: 0, count: 16)

    public init() {}

    public mutating func step(
        encoder: Int,
        delta: Int,
        span: Double,
        sensitivity: Double = 1,
        now: UInt64 = DispatchTime.now().uptimeNanoseconds
    ) -> Double {
        guard lastTurnNanos.indices.contains(encoder) else { return 0 }
        let previous = lastTurnNanos[encoder]
        let elapsed = previous == 0 ? 1.0 : Double(now &- previous) / 1_000_000_000.0
        lastTurnNanos[encoder] = now

        let perCount = max(span, .ulpOfOne) / 900.0
        let acceleration: Double = if elapsed < 0.035 {
            5
        } else if elapsed < 0.090 {
            3
        } else {
            1
        }
        return Double(delta) * perCount * acceleration * sensitivity
    }

    /// Integer variant for frame- or step-valued parameters: guarantees at least
    /// one step in the turn direction so slow turns never stall.
    public mutating func integerStep(
        encoder: Int,
        delta: Int,
        span: Double,
        sensitivity: Double = 1,
        now: UInt64 = DispatchTime.now().uptimeNanoseconds
    ) -> Int {
        guard delta != 0 else { return 0 }
        let scaled = step(encoder: encoder, delta: delta, span: span, sensitivity: sensitivity, now: now)
        let rounded = Int(scaled.rounded(.towardZero))
        guard rounded != 0 else { return delta > 0 ? 1 : -1 }
        return rounded
    }
}
