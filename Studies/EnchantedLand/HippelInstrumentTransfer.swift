import Foundation

/// How often and how long the song plays one Hippel program.
struct HippelProgramUsage {
    var triggerCounts: [Int: Int] = [:]
    /// Longest span from a trigger to the next trigger on that channel.
    var longestTicks = 1

    var mostCommonNote: Int {
        triggerCounts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 36
    }
}

/// One Cornucopia instrument standing in for a Hippel program (or for one
/// trigger note of it, when a fixed-pitch PCM attack must stay exact).
struct HippelTransferredInstrument {
    enum Pitch {
        /// Cornucopia note = Hippel note + offset.
        case relative(offset: Int)
        /// Every trigger plays this Cornucopia note (fixed-pitch PCM).
        case fixed(note: Int)
    }

    var program: HippelProgramKey
    /// Nil: serves every trigger note of the program.
    var triggerNote: Int?
    var instrument: Instrument
    var pitch: Pitch
    var report: String
}

enum HippelInstrumentTransfer {
    static let tickRate = 50.0
    /// Paula rate of the C-4 = 214 anchor the MOD importer uses as root.
    static let rootSampleRate = HippelCOSOModule.paulaClock / 214
    /// A 64-byte cycle at period 214 sounds 17.6 cents below an equal-
    /// tempered C-4, because the Paula clock is not a musical frequency.
    static let paulaCycleCents = 1200 * log2((HippelCOSOModule.paulaClock / (214 * 64)) / 261.625_565)
    private static let fixedAttackVariantLimit = 8

    static func transfer(
        module: HippelCOSOModule,
        program: HippelProgramKey,
        usage: HippelProgramUsage,
        name: String,
        color: InstrumentColor,
        ids: inout DeterministicIDs
    ) throws -> [HippelTransferredInstrument] {
        let horizon = max(usage.longestTicks, 1)
        let trace = try HippelVoiceSimulator.trace(module, program: program, tickCount: horizon + 1)
        let ticks = Array(trace.ticks.prefix(horizon))
        let start = ticks[0]

        if ticks.allSatisfy({ $0.source == .silent || $0.volume == 0 }) {
            throw TransferError.silentProgram(program)
        }

        // A PCM start that never hands over is an ordinary sample instrument.
        guard case let .pcm(sampleNumber, _, _) = start.source,
              let handoff = ticks.firstIndex(where: { $0.source != start.source })
        else {
            if case let .pcm(sampleNumber, _, _) = start.source {
                return [pcmInstrument(module: module, program: program, sample: sampleNumber, ticks: ticks,
                                      name: name, color: color, ids: &ids)]
            }
            return [try wavetable(module: module, program: program, trace: trace, body: ticks, attack: nil,
                                  usage: usage, name: name, color: color, ids: &ids)]
        }

        let body = Array(ticks[handoff...])
        let attack = AttackPart(sample: sampleNumber, ticks: handoff, transpose: start.transpose, volume: start.volume)
        let notes = usage.triggerCounts.keys.sorted()
        if attack.transpose >= 0x80, notes.count > 1, notes.count <= fixedAttackVariantLimit {
            return try notes.map { note in
                try wavetable(module: module, program: program, trace: trace, body: body, attack: attack,
                              usage: usage, triggerNote: note, name: name, color: color, ids: &ids)
            }
        }
        return [try wavetable(module: module, program: program, trace: trace, body: body, attack: attack,
                              usage: usage, name: name, color: color, ids: &ids)]
    }

    enum TransferError: Error, CustomStringConvertible {
        case silentProgram(HippelProgramKey)
        case mixedWindowLengths(HippelProgramKey)

        var description: String {
            switch self {
                case let .silentProgram(program): "\(program) never sounds"
                case let .mixedWindowLengths(program): "\(program) slides windows of different lengths"
            }
        }
    }

    private struct AttackPart {
        var sample: Int
        var ticks: Int
        var transpose: UInt8
        var volume: Int
    }

    // MARK: - Wavetable with optional PCM attack

    private static func wavetable(
        module: HippelCOSOModule,
        program: HippelProgramKey,
        trace: HippelVoiceTrace,
        body: [HippelVoiceTrace.Tick],
        attack: AttackPart?,
        usage: HippelProgramUsage,
        triggerNote: Int? = nil,
        name: String,
        color: InstrumentColor,
        ids: inout DeterministicIDs
    ) throws -> HippelTransferredInstrument {
        let windows = body.map { tick -> (sample: Int, start: Int, length: Int)? in
            guard case let .window(sample, start, length) = tick.source else { return nil }
            return (sample, start, length)
        }
        guard let firstWindow = windows.compactMap({ $0 }).first else {
            throw TransferError.silentProgram(program)
        }
        guard windows.compactMap({ $0 }).allSatisfy({ $0.length == firstWindow.length }) else {
            throw TransferError.mixedWindowLengths(program)
        }
        let windowLength = firstWindow.length
        let frameSize = max(16, windowLength) & ~1
        var notes: [String] = []

        // The bank samples the slide on a uniform tick grid. Cornucopia
        // rounds the sweep position, so frame i sounds around tick i * step.
        // A window bank holds every slide position up to 256 frames, which
        // keeps one frame per tick for all Enchanted Land programs.
        let lastChange = windows.indices.last { index in
            index > 0 && windows[index] != nil && !sameWindow(windows[index], windows[index - 1])
        } ?? 0
        let singleSource = windows.compactMap({ $0 }).allSatisfy { $0.sample == firstWindow.sample }
        let windowed = singleSource && windowLength >= 16
        let frameLimit = windowed ? WavetableWindowBank.maxFrameCount : WavetableInstrument.maxFrameCount
        let step = max(1, Int((Double(lastChange) / Double(frameLimit - 1)).rounded(.up)))
        let frameCount = lastChange == 0 ? 1 : min(frameLimit, lastChange / step + 1)
        let frameWindows = (0..<frameCount).map { index in
            let tick = min(windows.count - 1, index * step)
            return windows[tick...].compactMap({ $0 }).first ?? windows[...tick].compactMap({ $0 }).last ?? firstWindow
        }
        var frames: [Float] = []
        var windowBank: WavetableWindowBank?
        if windowed {
            windowBank = WavetableWindowBank(
                sourceName: "Hippel sample \(firstWindow.sample)",
                source: module.samples[firstWindow.sample].data.map { Float($0) / 128 },
                frameOffsets: frameWindows.map(\.start),
                windowLength: frameSize)
        } else {
            for window in frameWindows {
                let data = module.samples[window.sample].data
                let cycle = (0..<window.length).map { offset in
                    window.start + offset < data.count ? Float(data[window.start + offset]) / 128 : 0
                }
                frames += resampled(cycle, to: frameSize)
            }
        }
        let distinctPositions = Set(windows.compactMap { $0.map(\.start) }).count
        notes.append((windowed ? "window bank" : "bank") + " \(frameCount)x\(frameSize) B from sample \(firstWindow.sample)"
            + (step > 1 ? ", one frame per \(step) ticks" : ", one frame per tick")
            + " for \(distinctPositions) slide positions")

        let cyclesPerByte = log2(64 / Double(windowLength)) * 12
        let offset = 24 + Int(cyclesPerByte.rounded())
        let cents = Int((paulaCycleCents + (cyclesPerByte - cyclesPerByte.rounded()) * 100).rounded())

        var synth = WavetableSynthProgram()
        if frameCount > 1 {
            synth.timbreSweep = WavetableTimbreSweep(
                isEnabled: true, startPosition: 0, endPosition: 1,
                duration: Double((frameCount - 1) * step) / tickRate, loopMode: .holdEnd)
        }

        let fallbackNote = triggerNote ?? usage.mostCommonNote
        let pitchLane = body.map { tick in
            tick.transpose < 0x80 ? Int(tick.transpose) : Int(tick.transpose & 0x7f) - fallbackNote
        }
        if body.contains(where: { $0.transpose >= 0x80 }) {
            notes.append("absolute body pitch folded onto note \(fallbackNote)")
        }
        let volumeLane = body.map { tick in tick.source == .silent ? 0 : tick.volume }
        let lanes = StepSequenceFitter.fit(pitch: pitchLane, volume: volumeLane)
        synth.stepSequence = lanes.sequence
        notes.append(lanes.summary)

        if trace.vibratoDepth > 0, trace.vibratoSpeed > 0 {
            let depth = trace.vibratoDepth
            let halfSpan = Double(depth - depth / 2)
            synth.vibrato = WavetablePitchModulation(
                isEnabled: true, shape: .triangle,
                rate: tickRate * Double(trace.vibratoSpeed) / Double(2 * depth),
                depthSemitones: 12 * log2(1 + halfSpan / 1024),
                delayDuration: Double(max(0, trace.vibratoDelay - (attack?.ticks ?? 0))) / tickRate)
            notes.append(String(format: "vibrato %.1f Hz +/-%.2f st after %d ticks",
                                synth.vibrato.rate, synth.vibrato.depthSemitones, trace.vibratoDelay))
        }

        var wavetableAttack: WavetableAttack?
        if let attack {
            let data = module.samples[attack.sample].data.map { Float($0) / 128 }
            let rate: Double
            let root: Note
            if attack.transpose >= 0x80 {
                rate = HippelCOSOModule.paulaClock / Double(HippelCOSOModule.period(forNote: Int(attack.transpose & 0x7f)))
                root = Note(midiNote: fallbackNote + offset) ?? Note(.c, octave: 4)
                notes.append("fixed-pitch PCM attack, sample \(attack.sample), \(attack.ticks) ticks"
                    + (triggerNote == nil && usage.triggerCounts.count > 1 ? ", exact at note \(fallbackNote) only" : ""))
            } else {
                rate = rootSampleRate * pow(2, Double(attack.transpose) / 12)
                root = Note(midiNote: 60 + offset - 24) ?? Note(.c, octave: 4)
                notes.append("PCM attack, sample \(attack.sample), \(attack.ticks) ticks")
            }
            let consumed = Int((Double(attack.ticks) * rate / tickRate).rounded())
            wavetableAttack = WavetableAttack(
                id: ids.next(), name: "\(name) attack",
                metadata: SampleMetadata(frameCount: data.count, sampleRate: rate, channelCount: 1),
                frames: data, rootNote: root, level: Double(attack.volume) / 64,
                endFrame: consumed < data.count ? consumed : nil, crossfadeCycles: 0)
        }

        let instrumentName = triggerNote.map { "\(name) \(Note(midiNote: $0 + offset)?.trackerName ?? "")" } ?? name
        let instrument = WavetableInstrument(
            id: ids.next(), name: instrumentName, color: color, waveform: .custom,
            frameCount: frameCount, frameSize: frameSize, frames: frames,
            synthProgram: synth, attack: wavetableAttack, fineTuneCents: cents, windowBank: windowBank)
        return HippelTransferredInstrument(
            program: program,
            triggerNote: triggerNote, instrument: .wavetable(instrument), pitch: .relative(offset: offset),
            report: notes.joined(separator: "; "))
    }

    private static func sameWindow(_ a: (sample: Int, start: Int, length: Int)?, _ b: (sample: Int, start: Int, length: Int)?) -> Bool {
        switch (a, b) {
            case (nil, nil): true
            case let (x?, y?): x.sample == y.sample && x.start == y.start && x.length == y.length
            default: false
        }
    }

    private static func resampled(_ cycle: [Float], to size: Int) -> [Float] {
        guard cycle.count != size, !cycle.isEmpty else { return cycle }
        return (0..<size).map { cycle[$0 * cycle.count / size] }
    }

    // MARK: - Plain PCM

    private static func pcmInstrument(
        module: HippelCOSOModule,
        program: HippelProgramKey,
        sample: Int,
        ticks: [HippelVoiceTrace.Tick],
        name: String,
        color: InstrumentColor,
        ids: inout DeterministicIDs
    ) -> HippelTransferredInstrument {
        let source = module.samples[sample]
        let frames = source.data.map { Float($0) / 128 }
        let volumes = ticks.map(\.volume)
        let peak = max(1, volumes.max() ?? 1)
        var envelope: SampleVolumeEnvelope?
        if Set(volumes).count > 1 {
            var points: [SampleVolumeEnvelopePoint] = []
            for (tick, volume) in volumes.enumerated() where tick == 0 || volume != volumes[tick - 1] {
                points.append(.init(tick: tick, value: UInt8((volume * 64 + peak / 2) / peak)))
            }
            envelope = SampleVolumeEnvelope(points: points)
        }
        let loop = source.loopLength > 2 ? SampleLoop(startFrame: source.loopStart, endFrame: source.loopStart + source.loopLength) : nil
        let instrument = SampleInstrument(
            id: ids.next(), name: name, color: color,
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: rootSampleRate, channelCount: 1),
            frames: frames, source: SampleSource(kind: .importedModule, detail: "Hippel COSO sample \(sample)"),
            defaultVolume: 64, rootNote: Note(.c, octave: 4), outputLevel: Double(peak) / 64,
            loop: loop, volumeEnvelope: envelope)
        let transpose = ticks[0].transpose
        let pitch: HippelTransferredInstrument.Pitch = transpose >= 0x80
            ? .fixed(note: Int(transpose & 0x7f) + 24)
            : .relative(offset: 24 + Int(transpose))
        let detail = transpose >= 0x80 ? "fixed note \(Note(midiNote: Int(transpose & 0x7f) + 24)?.trackerName ?? "?")" : "note-relative"
        return HippelTransferredInstrument(
            program: program, triggerNote: nil, instrument: .sample(instrument), pitch: pitch,
            report: "PCM sample \(sample), \(detail), volume \(peak)" + (envelope == nil ? "" : " with \(envelope!.points.count)-point envelope"))
    }
}
