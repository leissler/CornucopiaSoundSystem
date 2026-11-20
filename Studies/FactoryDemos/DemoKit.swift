import Foundation

/// Shared helpers for the factory demo generators: deterministic identifiers,
/// pattern cell placement and the synthesized PCM the window banks scan.
struct DemoIDs {
    private var counter = 1
    private let prefix: String

    init(prefix: String) { self.prefix = prefix }

    mutating func next() -> UUID {
        defer { counter += 1 }
        return UUID(uuidString: String(format: "%@-%012X", prefix, counter))!
    }
}

extension Pattern {
    mutating func put(_ row: Int, _ channel: Int, _ midi: Int? = nil, _ instrument: Int? = nil,
                      volume: UInt8? = nil, effect: EffectCommand? = nil) {
        guard rows.indices.contains(row) else { return }
        rows[row].cells[channel] = PatternCell(note: midi.flatMap(Note.init(midiNote:)), instrument: instrument,
                                               volume: volume, effect: effect)
    }
}

/// Deterministic PCM sources. None of them is a recording: every sample is
/// computed here, so the demos ship no third-party material.
enum DemoSources {
    /// A sustained tone with a 64-sample cycle whose ten partials drift in
    /// level and phase, so consecutive cycles morph like a sampled string.
    static func tideTone(cycles: Int, cycle: Int = 64) -> [Float] {
        var samples: [Float] = []
        for index in 0..<cycles {
            let t = Double(index) / Double(max(1, cycles - 1))
            var block = (0..<cycle).map { n -> Double in
                (1...10).reduce(0.0) { sum, harmonic in
                    let h = Double(harmonic)
                    let level = pow(h, -0.85) * (0.55 + 0.45 * sin(2 * .pi * (t * 0.8 * h / 3 + h * 0.37)))
                    let phase = 2 * .pi * 0.9 * t * Double(harmonic % 3)
                    return sum + level * sin(2 * .pi * h * Double(n) / Double(cycle) + phase)
                }
            }
            let peak = block.map(abs).max() ?? 1
            block = block.map { $0 / peak * 0.92 }
            samples += block.map(Float.init)
        }
        return samples
    }

    /// A band-limited saw whose harmonic count opens over time, cycle by
    /// cycle: a scanned low-pass sweep.
    static func openingSaw(cycles: Int, cycle: Int = 64) -> [Float] {
        var samples: [Float] = []
        for index in 0..<cycles {
            let t = Double(index) / Double(max(1, cycles - 1))
            let harmonics = 1 + Int(22 * pow(t, 1.4))
            var block = (0..<cycle).map { n -> Double in
                (1...harmonics).reduce(0.0) { $0 + sin(2 * .pi * Double($1 * n) / Double(cycle)) / Double($1) }
            }
            let peak = block.map(abs).max() ?? 1
            block = block.map { $0 / peak * 0.95 }
            samples += block.map(Float.init)
        }
        return samples
    }

    /// Windows of a falling sine: window k holds an integer number of cycles,
    /// so every window loops click-free while the scan drops the pitch.
    static func kickGrains(windows: Int, window: Int = 256) -> [Float] {
        (0..<windows).flatMap { index -> [Float] in
            let cycles = max(1, Int((8 * exp(-Double(index) / 3.2)).rounded()))
            return (0..<window).map { Float(0.95 * sin(2 * .pi * Double(cycles * $0) / Double(window))) }
        }
    }

    /// White noise through a one-pole low-pass whose cutoff falls, levelled
    /// per window so the volume lane alone shapes the decay.
    static func darkeningNoise(windows: Int, window: Int, seed: UInt64) -> [Float] {
        var state = seed
        var lowpassed = 0.0
        return (0..<windows).flatMap { index -> [Float] in
            let coefficient = 0.95 * exp(-Double(index) / Double(windows) * 2.5) + 0.05
            var block = (0..<window).map { _ -> Double in
                state = state &* 6364136223846793005 &+ 1442695040888963407
                let white = Double(Int64(bitPattern: state >> 1) % 65_536) / 32_768 - 1
                lowpassed += coefficient * (white - lowpassed)
                return lowpassed
            }
            let peak = max(0.0001, block.map(abs).max() ?? 1)
            block = block.map { $0 / peak * 0.9 }
            return block.map(Float.init)
        }
    }
}

enum DemoInstruments {
    static func scan(
        _ ids: inout DemoIDs,
        name: String,
        color: InstrumentColor,
        source: [Float],
        sourceName: String,
        window: Int,
        stride: Int,
        frames: Int,
        ticksPerFrame: Int = 1,
        loopMode: WavetableTimbreSweep.LoopMode = .holdEnd,
        level: Double = 1,
        program configure: (inout WavetableSynthProgram) -> Void = { _ in }
    ) -> Instrument {
        let bank = WavetableWindowBank.linearScan(sourceName: sourceName, source: source,
                                                  windowLength: window, stride: stride, count: frames)
        var program = WavetableSynthProgram()
        let count = bank.frameOffsets.count
        if count > 1 {
            program.timbreSweep = WavetableTimbreSweep(
                isEnabled: true, startPosition: 0, endPosition: 1,
                duration: Double((count - 1) * ticksPerFrame) / WavetableMacroCompiler.tickRate,
                loopMode: loopMode)
        }
        configure(&program)
        return .wavetable(WavetableInstrument(
            id: ids.next(), name: name, color: color, waveform: .custom,
            frameCount: count, frameSize: window, outputLevel: level,
            synthProgram: program, windowBank: bank))
    }

    static func volumeLane(_ volumes: [Int], ticksPerStep: Int = 1, loopStart: Int? = nil) -> InstrumentStepSequence {
        InstrumentStepSequence(isEnabled: true, ticksPerStep: ticksPerStep, loopStart: loopStart,
                               steps: volumes.enumerated().map { .init(id: $0.offset, volume: $0.element) })
    }

    static func drums(_ ids: inout DemoIDs) -> [Instrument] {
        let noise = DemoSources.darkeningNoise(windows: 40, window: 128, seed: 0x5EED)
        return [
            scan(&ids, name: "Grain Kick", color: .red, source: DemoSources.kickGrains(windows: 24),
                 sourceName: "Falling sine grains", window: 256, stride: 256, frames: 24) {
                $0.stepSequence = volumeLane([64, 64, 62, 58, 54, 48, 42, 36, 30, 24, 18, 12, 8, 4, 0])
            },
            scan(&ids, name: "Noise Snare", color: .orange, source: noise, sourceName: "Darkening noise",
                 window: 128, stride: 128, frames: 40) {
                $0.stepSequence = volumeLane([64, 58, 50, 42, 34, 28, 22, 17, 13, 10, 7, 5, 3, 2, 1, 0])
            },
            scan(&ids, name: "Noise Hat", color: .yellow, source: noise, sourceName: "Darkening noise",
                 window: 32, stride: 32, frames: 24, level: 0.7) {
                $0.stepSequence = volumeLane([56, 30, 14, 6, 0])
            },
        ]
    }
}
