import Foundation

/// Packs per-tick Hippel pitch and volume lanes into Cornucopia's shared-clock
/// step sequence: at most 32 steps, one tick length for both lanes, one loop.
enum StepSequenceFitter {
    struct Fit {
        var sequence: InstrumentStepSequence
        var summary: String
    }

    private struct Value: Equatable {
        var pitch: Int
        var volume: Int
    }

    private struct Candidate {
        var values: [Value]
        var ticksPerStep: Int
        var loopStart: Int?

        func value(atTick tick: Int) -> Value {
            var index = tick / ticksPerStep
            if index >= values.count {
                index = loopStart.map { $0 + (index - $0) % (values.count - $0) } ?? values.count - 1
            }
            return values[index]
        }
    }

    static func fit(pitch: [Int], volume: [Int]) -> Fit {
        let lane = normalized(pitch: pitch, volume: volume)
        let maxSteps = InstrumentStepSequence.maxSteps
        var exact: Candidate?
        for ticksPerStep in 1...16 {
            for candidate in candidates(lane, ticksPerStep: ticksPerStep, maxSteps: maxSteps)
                where candidate.values.count <= maxSteps && error(candidate, lane) == 0
            {
                if exact == nil || candidate.values.count < exact!.values.count { exact = candidate }
            }
        }
        if let exact {
            return Fit(sequence: sequence(exact), summary: describe(exact) + ", exact")
        }

        var best: (candidate: Candidate, error: Double)?
        for ticksPerStep in 1...16 {
            let blocks = stride(from: 0, to: lane.count, by: ticksPerStep).map { lane[$0] }
            let candidate = Candidate(values: Array(blocks.prefix(maxSteps)), ticksPerStep: ticksPerStep, loopStart: nil)
            let score = error(candidate, lane)
            if best == nil || score < best!.error { best = (candidate, score) }
        }
        let chosen = best!.candidate
        let pitchMisses = lane.indices.filter { chosen.value(atTick: $0).pitch != lane[$0].pitch }.count
        let volumeError = Double(lane.indices.map { abs(chosen.value(atTick: $0).volume - lane[$0].volume) }.reduce(0, +)) / Double(lane.count)
        return Fit(sequence: sequence(chosen), summary: describe(chosen)
            + String(format: ", approximated: %d of %d ticks off pitch, mean volume error %.1f", pitchMisses, lane.count, volumeError))
    }

    /// Pitch under zero volume is inaudible; inheriting the neighbour's value
    /// lets silent ticks merge into longer steps.
    private static func normalized(pitch: [Int], volume: [Int]) -> [Value] {
        var result: [Value] = []
        let firstAudible = volume.indices.first { volume[$0] > 0 }.map { pitch[$0] } ?? 0
        for index in pitch.indices {
            let audiblePitch = volume[index] > 0 ? pitch[index] : (result.last?.pitch ?? firstAudible)
            result.append(Value(pitch: min(24, max(-24, audiblePitch)), volume: min(64, max(0, volume[index]))))
        }
        return result
    }

    private static func candidates(_ lane: [Value], ticksPerStep: Int, maxSteps: Int) -> [Candidate] {
        let blocks = stride(from: 0, to: lane.count, by: ticksPerStep).map { lane[$0] }
        var result: [Candidate] = []
        var holdCount = blocks.count
        while holdCount > 1, blocks[holdCount - 2] == blocks[holdCount - 1] { holdCount -= 1 }
        result.append(Candidate(values: Array(blocks.prefix(holdCount)), ticksPerStep: ticksPerStep, loopStart: nil))
        for loopStart in 0..<min(blocks.count, maxSteps) {
            for period in 1...max(1, min(maxSteps - loopStart, blocks.count - loopStart)) {
                let repeats = (loopStart..<blocks.count).allSatisfy { blocks[$0] == blocks[loopStart + ($0 - loopStart) % period] }
                if repeats {
                    result.append(Candidate(values: Array(blocks[0..<(loopStart + period)]), ticksPerStep: ticksPerStep, loopStart: loopStart))
                    break
                }
            }
        }
        return result
    }

    private static func error(_ candidate: Candidate, _ lane: [Value]) -> Double {
        lane.indices.reduce(0) { total, tick in
            let value = candidate.value(atTick: tick)
            return total + (value.pitch == lane[tick].pitch ? 0 : 8) + Double(abs(value.volume - lane[tick].volume)) / 8
        }
    }

    private static func sequence(_ candidate: Candidate) -> InstrumentStepSequence {
        InstrumentStepSequence(
            isEnabled: true,
            ticksPerStep: candidate.ticksPerStep,
            loopStart: candidate.loopStart,
            steps: candidate.values.enumerated().map { .init(id: $0.offset, pitch: $0.element.pitch, volume: $0.element.volume) })
    }

    private static func describe(_ candidate: Candidate) -> String {
        "sequence \(candidate.values.count) steps x \(candidate.ticksPerStep) ticks"
            + (candidate.loopStart.map { ", loop from \($0)" } ?? ", hold")
    }
}

/// Stable identifiers, so regenerating the study yields identical files.
struct DeterministicIDs {
    private var counter: Int
    private let prefix: String

    init(prefix: String = "454E4348-414E-5445-444C", start: Int = 1) {
        self.prefix = prefix
        self.counter = start
    }

    mutating func next() -> UUID {
        defer { counter += 1 }
        return UUID(uuidString: String(format: "%@-%012X", prefix, counter))!
    }
}
