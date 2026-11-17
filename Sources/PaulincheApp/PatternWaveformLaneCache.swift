import PaulincheCore

/// Memoizes the waveform-lane analysis for the currently shown pattern. The
/// analysis scans sample frames and is too expensive to re-run for
/// playhead-driven view updates, which don't change any of its inputs.
///
/// Instrument-only changes (a region or loop encoder spinning in the
/// instrument editor) arrive many times per second; recomputing per tick
/// stalls the main thread and makes the whole app drag. For those the cache
/// hands back the previous snapshot and asks the caller to schedule a
/// debounced recompute once the turning settles. Every other input change
/// (pattern switch, tempo, speed, channel count) recomputes synchronously so
/// the grid never shows another pattern's lanes.
struct PatternWaveformLaneCache {
    enum Freshness {
        case fresh
        case needsDebouncedRefresh
    }

    private struct Inputs: Equatable {
        var pattern: Pattern
        var instruments: [Instrument]
        var tempo: Int
        var speed: Int
        var groove: [Int]
        var channelCount: Int
        var wavetableHeadroom: Double

        init(pattern: Pattern, song: PaulincheSong, wavetableHeadroom: Double) {
            self.pattern = pattern
            self.instruments = song.instruments
            self.tempo = song.tempo
            self.speed = song.speed
            self.groove = song.groove
            self.channelCount = song.channelCount
            self.wavetableHeadroom = WavetableInstrument.clampedOscillatorHeadroom(wavetableHeadroom)
        }

        func differsOnlyInInstruments(from other: Inputs) -> Bool {
            pattern == other.pattern
                && tempo == other.tempo
                && speed == other.speed
                && groove == other.groove
                && channelCount == other.channelCount
                && wavetableHeadroom == other.wavetableHeadroom
        }
    }

    private var inputs: Inputs?
    private var cachedSnapshot = PatternWaveformLaneSnapshot.empty

    mutating func snapshot(
        pattern: Pattern,
        song: PaulincheSong,
        wavetableHeadroom: Double
    ) -> (PatternWaveformLaneSnapshot, Freshness) {
        let inputs = Inputs(pattern: pattern, song: song, wavetableHeadroom: wavetableHeadroom)
        if self.inputs == inputs {
            return (cachedSnapshot, .fresh)
        }
        if let previous = self.inputs, inputs.differsOnlyInInstruments(from: previous) {
            return (cachedSnapshot, .needsDebouncedRefresh)
        }
        return (recompute(pattern: pattern, song: song, wavetableHeadroom: wavetableHeadroom), .fresh)
    }

    @discardableResult
    mutating func recompute(
        pattern: Pattern,
        song: PaulincheSong,
        wavetableHeadroom: Double
    ) -> PatternWaveformLaneSnapshot {
        let snapshot = PaulinchePerformanceDiagnostics.measure("PatternWaveformLanes.analyze") {
            PatternWaveformLaneAnalyzer.analyze(
                pattern: pattern,
                song: song,
                wavetableHeadroom: wavetableHeadroom
            )
        }
        inputs = Inputs(pattern: pattern, song: song, wavetableHeadroom: wavetableHeadroom)
        cachedSnapshot = snapshot
        return snapshot
    }
}

struct PatternGhostFlagCache {
    private struct Inputs: Equatable {
        var pattern: Pattern
        var instruments: [Instrument]
        var tempo: Int
        var speed: Int
        var groove: [Int]
        var channelCount: Int

        init(pattern: Pattern, song: PaulincheSong) {
            self.pattern = pattern
            self.instruments = song.instruments
            self.tempo = song.tempo
            self.speed = song.speed
            self.groove = song.groove
            self.channelCount = song.channelCount
        }
    }

    private var inputs: Inputs?
    private var cachedFlags: [PatternGhostFlag] = []

    mutating func flags(pattern: Pattern, song: PaulincheSong) -> [PatternGhostFlag] {
        let currentInputs = Inputs(pattern: pattern, song: song)
        if inputs == currentInputs {
            return cachedFlags
        }
        let analyzed = PaulinchePerformanceDiagnostics.measure("PatternGhostFlags.analyze") {
            PatternGhostFlagAnalyzer.analyze(pattern: pattern, song: song)
        }
        let normalizedChannelCount = max(1, song.channelCount)
        let filtered = analyzed.filter { $0.channel >= 0 && $0.channel < normalizedChannelCount }
        inputs = currentInputs
        cachedFlags = filtered
        return filtered
    }
}
