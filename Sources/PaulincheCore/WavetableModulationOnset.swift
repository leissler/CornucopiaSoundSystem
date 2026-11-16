/// Shared onset timing for the four periodic wavetable modulators. Delay
/// suppresses modulation depth while the LFO phase keeps running; Fade In
/// then raises the effective depth linearly to its configured target.
public enum WavetableModulationOnset {
    public static let maximumDelayDuration = 1.0
    public static let maximumFadeInDuration = 2.0

    public static func clampedDelayDuration(_ duration: Double) -> Double {
        guard duration.isFinite else { return 0 }
        return min(maximumDelayDuration, max(0, duration))
    }

    public static func clampedFadeInDuration(_ duration: Double) -> Double {
        guard duration.isFinite else { return 0 }
        return min(maximumFadeInDuration, max(0, duration))
    }

    public static func endDuration(delayDuration: Double, fadeInDuration: Double) -> Double {
        clampedDelayDuration(delayDuration) + clampedFadeInDuration(fadeInDuration)
    }

    public static func depthScale(
        delayDuration: Double,
        fadeInDuration: Double,
        seconds: Double
    ) -> Double {
        let delay = clampedDelayDuration(delayDuration)
        guard seconds >= delay else { return 0 }
        let fadeIn = clampedFadeInDuration(fadeInDuration)
        guard fadeIn > 0 else { return 1 }
        return min(1, max(0, (seconds - delay) / fadeIn))
    }
}
