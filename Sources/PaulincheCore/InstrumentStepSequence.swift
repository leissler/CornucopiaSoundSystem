import Foundation

/// Two lanes sharing a note-relative PAL tick clock. Pitch is additive in
/// semitones; volume multiplies the envelope and tracker volume (0...64).
public struct InstrumentStepSequence: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Sendable, Identifiable {
        public var id: Int
        public var pitch: Int
        public var volume: Int

        public init(id: Int, pitch: Int = 0, volume: Int = 64) {
            self.id = id
            self.pitch = min(24, max(-24, pitch))
            self.volume = min(64, max(0, volume))
        }
    }

    public static let maxSteps = 32
    public var isEnabled: Bool
    public var ticksPerStep: Int
    /// Nil holds the final step. Otherwise play the introduction once, then
    /// repeat from this zero-based step through the end.
    public var loopStart: Int?
    public var steps: [Step]

    public init(isEnabled: Bool = false, ticksPerStep: Int = 1,
                loopStart: Int? = 0, steps: [Step] = [.init(id: 0)]) {
        self.isEnabled = isEnabled
        self.ticksPerStep = ticksPerStep
        self.loopStart = loopStart
        self.steps = steps
        self = normalized()
    }

    public func normalized() -> Self {
        var result = self
        result.ticksPerStep = min(16, max(1, ticksPerStep))
        var used = Set<Int>()
        result.steps = steps.prefix(Self.maxSteps).enumerated().map { index, step in
            var id = step.id
            if used.contains(id) { id = index }
            while used.contains(id) { id += 1 }
            used.insert(id)
            return Step(id: id, pitch: step.pitch, volume: step.volume)
        }
        if result.steps.isEmpty { result.steps = [.init(id: 0)] }
        result.loopStart = loopStart.map { min(result.steps.count - 1, max(0, $0)) }
        return result
    }

    public func step(atTick tick: Int) -> Step {
        guard !steps.isEmpty else { return .init(id: 0) }
        var index = max(0, tick) / max(1, ticksPerStep)
        if index >= steps.count, let start = loopStart {
            let start = min(steps.count - 1, max(0, start))
            index = start + (index - start) % (steps.count - start)
        }
        return steps[min(steps.count - 1, index)]
    }

    public mutating func appendStep() {
        guard steps.count < Self.maxSteps else { return }
        var step = steps.last ?? .init(id: 0)
        step.id = (steps.map(\.id).max() ?? -1) + 1
        steps.append(step)
    }

    public mutating func removeStep(id: Int) {
        guard steps.count > 1, let index = steps.firstIndex(where: { $0.id == id }) else { return }
        steps.remove(at: index)
        if let start = loopStart { loopStart = min(steps.count - 1, start > index ? start - 1 : start) }
    }

    public mutating func moveStep(id: Int, by delta: Int) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { return }
        let destination = min(steps.count - 1, max(0, index + delta))
        let loopID = loopStart.map { steps[$0].id }
        let step = steps.remove(at: index)
        steps.insert(step, at: destination)
        if let loopID { loopStart = steps.firstIndex { $0.id == loopID } }
    }
}

public struct InstrumentStepSequenceAssignment: Equatable, Sendable {
    public var instrumentID: UUID
    public var sequence: InstrumentStepSequence

    public init(instrumentID: UUID, sequence: InstrumentStepSequence) {
        self.instrumentID = instrumentID
        self.sequence = sequence
    }
}
