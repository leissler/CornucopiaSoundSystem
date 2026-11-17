import Accelerate
import Foundation

public enum WavetableFrameShape: String, CaseIterable, Sendable {
    case sine
    case triangle
    case saw
    case square
    case noise
    case silence
}

public enum WavetableFrameTransform: String, CaseIterable, Sendable {
    case normalize
    case removeDC
    case smooth
    case invert
    case reverse
}

public enum WavetableEditor {
    public static func generatedInstrument(
        name: String,
        waveform: ChipWaveform,
        frameCount: Int = 1,
        frameSize: Int = 64,
        duty: Double = 0.5
    ) -> WavetableInstrument {
        WavetableInstrument(
            name: name,
            waveform: waveform,
            frameCount: frameCount,
            frameSize: frameSize,
            duty: duty
        )
    }

    public static func generatedFrames(
        waveform: ChipWaveform,
        frameCount: Int,
        frameSize: Int,
        duty: Double = 0.5,
        timbre: WavetableTimbre = WavetableTimbre(),
        customBase: [Float]? = nil
    ) -> [Float] {
        let safeFrameCount = max(1, frameCount)
        let safeFrameSize = max(16, frameSize)

        // A custom bank is literal data — the drawn cycles ARE the sound.
        // Timbre generators never regenerate over it (their cards are
        // unavailable for custom); the enabled flags merely lie dormant so a
        // custom round-trip back to a generated waveform restores the exact
        // pre-custom bank instead of silently losing the timbre settings.
        if waveform == .custom, let customBase, !customBase.isEmpty {
            let base = resampledCycle(customBase, to: safeFrameSize)
            return (0..<safeFrameCount).flatMap { _ in base }
        }

        // With active timbre generators the bank dimension belongs to them:
        // every frame starts from the same base cycle and the generators
        // produce the variation across the bank.
        if timbre.isActive {
            let base = generatedSingleFrame(waveform: waveform, frameSize: safeFrameSize, duty: duty)
            return conditionedGeneratedBank(
                timbreBank(base: base, frameCount: safeFrameCount, timbre: timbre),
                frameCount: safeFrameCount,
                frameSize: safeFrameSize
            )
        }

        // A duty/PWM-driven bank owns the bank dimension the same way timbre
        // generators do above: every frame sweeps the shape position (pulse
        // duty, or saw/triangle rise/fall asymmetry) across a fixed 0.10..0.90
        // range, and PWM/frame-scan pick which frame plays. Below one frame
        // there's nothing to sweep, so the single frame just uses `duty`
        // as-is — this keeps every existing single-frame or timbre-baked
        // saw/triangle instrument sounding exactly as before; only the
        // previously-unused "multi-frame, no timbre, saw/triangle" case
        // (frames were silently identical copies) changes.
        guard waveform.isPWMCapable, safeFrameCount > 1 else {
            let bank = (0..<safeFrameCount).flatMap { _ in
                generatedSingleFrame(waveform: waveform, frameSize: safeFrameSize, duty: duty)
            }
            return conditionedGeneratedBank(bank, frameCount: safeFrameCount, frameSize: safeFrameSize)
        }
        let bank = (0..<safeFrameCount).flatMap { frameIndex -> [Float] in
            let progress = Double(frameIndex) / Double(max(1, safeFrameCount - 1))
            let frameDuty = 0.10 + (0.80 * progress)
            return dutySweptFrame(waveform: waveform, frameSize: safeFrameSize, duty: frameDuty)
        }
        return conditionedGeneratedBank(bank, frameCount: safeFrameCount, frameSize: safeFrameSize)
    }

    /// A single cycle at a specific shape position within a duty/PWM sweep —
    /// pulse's literal on/off duty, or a variable-slope ramp for saw/triangle
    /// (rising from -1 to 1 over `duty`, falling back over the remainder;
    /// duty 0.5 is exactly today's symmetric triangle, duty near 0 or 1
    /// approaches a sawtooth). Only called for `ChipWaveform.pwmCapable`.
    private static func dutySweptFrame(waveform: ChipWaveform, frameSize: Int, duty: Double) -> [Float] {
        let clampedDuty = min(0.95, max(0.05, duty))
        return (0..<frameSize).map { index in
            let phase = Double(index) / Double(frameSize)
            switch waveform {
                case .pulse:
                    return phase < clampedDuty ? 1 : -1
                case .saw, .triangle, .custom:
                    if phase < clampedDuty {
                        return Float(-1 + (2 * (phase / clampedDuty)))
                    } else {
                        return Float(1 - (2 * ((phase - clampedDuty) / (1 - clampedDuty))))
                    }
            }
        }
    }

    /// Frame regeneration for an existing instrument; a drawn (`custom`)
    /// waveform keeps its first frame as the base cycle instead of being
    /// wiped to silence.
    public static func regeneratedFrames(for instrument: WavetableInstrument) -> [Float] {
        generatedFrames(
            waveform: instrument.waveform,
            frameCount: instrument.frameCount,
            frameSize: instrument.frameSize,
            duty: instrument.duty,
            timbre: instrument.timbre,
            customBase: instrument.waveform == .custom ? frame(at: 0, in: instrument) : nil
        )
    }

    public static func setFrame(_ frame: [Float], at index: Int, in instrument: inout WavetableInstrument) {
        guard (0..<instrument.frameCount).contains(index) else { return }
        let normalized = normalizedFrame(frame, size: instrument.frameSize)
        let start = index * instrument.frameSize
        instrument.frames.replaceSubrange(start..<(start + instrument.frameSize), with: normalized)
    }

    public static func frame(at index: Int, in instrument: WavetableInstrument) -> [Float]? {
        guard (0..<instrument.frameCount).contains(index) else { return nil }
        let start = index * instrument.frameSize
        return Array(instrument.frames[start..<(start + instrument.frameSize)])
    }

    public static func trimFrames(_ range: Range<Int>, in instrument: inout WavetableInstrument) {
        let lower = max(0, range.lowerBound)
        let upper = min(instrument.frameCount, range.upperBound)
        guard lower < upper else { return }
        let start = lower * instrument.frameSize
        let end = upper * instrument.frameSize
        instrument.frames = Array(instrument.frames[start..<end])
        instrument.frameCount = upper - lower
    }

    /// Resizes a manually authored bank without regenerating it from frame zero.
    /// Existing frames are resampled independently; additional slots repeat the
    /// final authored frame so increasing the bank never introduces silence.
    public static func resizedFrames(
        for instrument: WavetableInstrument,
        frameCount: Int,
        frameSize: Int
    ) -> [Float] {
        let safeFrameCount = min(WavetableInstrument.maxFrameCount, max(1, frameCount))
        let safeFrameSize = max(16, frameSize) & ~1
        let fallback = Array(repeating: Float.zero, count: safeFrameSize)

        return (0..<safeFrameCount).flatMap { destinationIndex in
            let sourceIndex = min(destinationIndex, max(0, instrument.frameCount - 1))
            guard let source = frame(at: sourceIndex, in: instrument), !source.isEmpty else {
                return fallback
            }
            return resampledCycle(source, to: safeFrameSize)
        }
    }

    /// Inserts one frame and returns its final index. The caller chooses the
    /// source, which makes the primitive useful for blank, pasted, and cloned
    /// frames alike.
    @discardableResult
    public static func insertFrame(
        _ frame: [Float],
        at index: Int,
        in instrument: inout WavetableInstrument
    ) -> Int? {
        guard instrument.frameCount < WavetableInstrument.maxFrameCount else { return nil }
        let insertionIndex = min(instrument.frameCount, max(0, index))
        let normalized = normalizedFrame(frame, size: instrument.frameSize)
        instrument.frames.insert(contentsOf: normalized, at: insertionIndex * instrument.frameSize)
        instrument.frameCount += 1
        return insertionIndex
    }

    @discardableResult
    public static func duplicateFrame(at index: Int, in instrument: inout WavetableInstrument) -> Int? {
        guard let source = frame(at: index, in: instrument) else { return nil }
        return insertFrame(source, at: index + 1, in: &instrument)
    }

    /// Removes one frame while preserving the invariant that every wavetable
    /// has at least one playable cycle. Returns the new selection index.
    @discardableResult
    public static func removeFrame(at index: Int, in instrument: inout WavetableInstrument) -> Int? {
        guard instrument.frameCount > 1, (0..<instrument.frameCount).contains(index) else { return nil }
        let start = index * instrument.frameSize
        instrument.frames.removeSubrange(start..<(start + instrument.frameSize))
        instrument.frameCount -= 1
        return min(index, instrument.frameCount - 1)
    }

    /// Moves a frame as an atomic unit and returns the clamped destination.
    @discardableResult
    public static func moveFrame(
        from sourceIndex: Int,
        to destinationIndex: Int,
        in instrument: inout WavetableInstrument
    ) -> Int? {
        guard (0..<instrument.frameCount).contains(sourceIndex) else { return nil }
        let destination = min(instrument.frameCount - 1, max(0, destinationIndex))
        guard sourceIndex != destination,
              let source = frame(at: sourceIndex, in: instrument)
        else { return sourceIndex }

        let start = sourceIndex * instrument.frameSize
        instrument.frames.removeSubrange(start..<(start + instrument.frameSize))
        instrument.frames.insert(contentsOf: source, at: destination * instrument.frameSize)
        return destination
    }

    /// Inserts linear transition frames between adjacent authored cycles.
    /// Fewer frames may be inserted when the 32-frame bank limit is reached.
    @discardableResult
    public static func insertInterpolatedFrames(
        after index: Int,
        count requestedCount: Int,
        in instrument: inout WavetableInstrument
    ) -> Range<Int>? {
        guard requestedCount > 0,
              (0..<(instrument.frameCount - 1)).contains(index),
              let left = frame(at: index, in: instrument),
              let right = frame(at: index + 1, in: instrument)
        else { return nil }

        let insertionCount = min(requestedCount, WavetableInstrument.maxFrameCount - instrument.frameCount)
        guard insertionCount > 0 else { return nil }
        let frames = (1...insertionCount).flatMap { step -> [Float] in
            let progress = Float(step) / Float(insertionCount + 1)
            return zip(left, right).map { start, end in
                start + ((end - start) * progress)
            }
        }
        let insertionIndex = index + 1
        instrument.frames.insert(contentsOf: frames, at: insertionIndex * instrument.frameSize)
        instrument.frameCount += insertionCount
        return insertionIndex..<(insertionIndex + insertionCount)
    }

    public static func shapedFrame(
        _ shape: WavetableFrameShape,
        size: Int,
        noiseSeed: UInt64 = 0
    ) -> [Float] {
        let safeSize = max(16, size) & ~1
        switch shape {
            case .sine:
                return (0..<safeSize).map { index in
                    Float(sin(2 * Double.pi * Double(index) / Double(safeSize)))
                }
            case .triangle:
                return generatedFrames(waveform: .triangle, frameCount: 1, frameSize: safeSize)
            case .saw:
                return generatedFrames(waveform: .saw, frameCount: 1, frameSize: safeSize)
            case .square:
                return generatedFrames(waveform: .pulse, frameCount: 1, frameSize: safeSize, duty: 0.5)
            case .noise:
                let raw = (0..<safeSize).map { WavetableNoise.whiteSample(index: $0, seed: noiseSeed) }
                return transformedFrame(raw, using: .removeDC)
            case .silence:
                return Array(repeating: 0, count: safeSize)
        }
    }

    public static func transformedFrame(
        _ frame: [Float],
        using transform: WavetableFrameTransform
    ) -> [Float] {
        guard !frame.isEmpty else { return [] }
        switch transform {
            case .normalize:
                let peak = frame.map { abs($0) }.max() ?? 0
                guard peak > 0 else { return frame }
                return frame.map { min(1, max(-1, $0 / peak)) }
            case .removeDC:
                let mean = frame.reduce(Float.zero, +) / Float(frame.count)
                let centered = frame.map { $0 - mean }
                let peak = centered.map { abs($0) }.max() ?? 0
                guard peak > 1 else { return centered }
                return centered.map { $0 / peak }
            case .smooth:
                guard frame.count > 2 else { return frame }
                return frame.indices.map { index in
                    let previous = frame[(index - 1 + frame.count) % frame.count]
                    let next = frame[(index + 1) % frame.count]
                    return (previous + (2 * frame[index]) + next) / 4
                }
            case .invert:
                return frame.map { -$0 }
            case .reverse:
                return Array(frame.reversed())
        }
    }

    /// Draws a continuous stroke into a frame. Filling the full range between
    /// reports avoids holes when the pointer moves faster than sample spacing.
    public static func drawing(
        in frame: [Float],
        fromIndex: Int,
        fromValue: Float,
        toIndex: Int,
        toValue: Float
    ) -> [Float] {
        guard !frame.isEmpty else { return frame }
        let startIndex = min(frame.count - 1, max(0, fromIndex))
        let endIndex = min(frame.count - 1, max(0, toIndex))
        let clampedStartValue = min(1, max(-1, fromValue))
        let clampedEndValue = min(1, max(-1, toValue))
        let lower = min(startIndex, endIndex)
        let upper = max(startIndex, endIndex)
        var result = frame

        if lower == upper {
            result[lower] = clampedEndValue
            return result
        }

        for index in lower...upper {
            let progress = Float(index - startIndex) / Float(endIndex - startIndex)
            result[index] = clampedStartValue + ((clampedEndValue - clampedStartValue) * progress)
        }
        return result
    }

    // MARK: - Timbre bank

    /// Bakes ring modulation and a resonant filter sweep into a frame bank.
    /// Both act on a single periodic cycle, so the result of each stage is
    /// again a valid single cycle — the OCS player then only scans frames.
    static func timbreBank(base: [Float], frameCount: Int, timbre: WavetableTimbre) -> [Float] {
        guard !base.isEmpty else { return [] }
        var bank: [[Float]] = (0..<frameCount).map { frameIndex in
            let progress = frameCount > 1 ? Double(frameIndex) / Double(frameCount - 1) : 0
            var cycle = base
            if timbre.ringMod.isEnabled {
                let depth = timbre.ringMod.sweepsAcrossBank
                    ? timbre.ringMod.depth * progress
                    : timbre.ringMod.depth
                cycle = ringModulatedCycle(cycle, harmonic: timbre.ringMod.harmonic, depth: depth)
            }
            if timbre.filter.isEnabled {
                let cutoff = timbre.filter.cutoffStart
                    + ((timbre.filter.cutoffEnd - timbre.filter.cutoffStart) * progress)
                cycle = filteredCycle(cycle, filter: timbre.filter, cutoff: cutoff)
            }
            return cycle
        }

        // Normalize the whole bank by a common factor so the relative
        // loudness of the sweep survives; only ever scale down (resonance
        // peaks above 1.0 would clip Paula's 8-bit range).
        let peak = bank.flatMap { $0 }.map { abs($0) }.max() ?? 0
        if peak > 1 {
            let scale = Float(1) / peak
            bank = bank.map { cycle in cycle.map { $0 * scale } }
        }
        return bank.flatMap { $0 }
    }

    private static func ringModulatedCycle(_ cycle: [Float], harmonic: Int, depth: Double) -> [Float] {
        guard depth > 0 else { return cycle }
        let count = cycle.count
        return cycle.enumerated().map { index, value in
            let modulator = sin(2 * Double.pi * Double(harmonic) * Double(index) / Double(count))
            let wet = Double(value) * modulator
            return Float(((1 - depth) * Double(value)) + (depth * wet))
        }
    }

    private struct DFTBasis: Sendable {
        let count: Int
        let maxHarmonic: Int
        let cosines: [Double]
        let sines: [Double]

        init(count: Int) {
            self.count = count
            let maxHarmonic = count / 2
            self.maxHarmonic = maxHarmonic
            var cosines = [Double](repeating: 0, count: (maxHarmonic + 1) * count)
            var sines = [Double](repeating: 0, count: (maxHarmonic + 1) * count)
            if maxHarmonic >= 1 {
                for harmonic in 1...maxHarmonic {
                    let rowOffset = harmonic * count
                    for index in 0..<count {
                        let angle = 2 * Double.pi * Double(harmonic) * Double(index) / Double(count)
                        cosines[rowOffset + index] = cos(angle)
                        sines[rowOffset + index] = sin(angle)
                    }
                }
            }
            self.cosines = cosines
            self.sines = sines
        }
    }

    private static let dftBasisLock = NSLock()
    private nonisolated(unsafe) static var dftBasisCache: [Int: DFTBasis] = [:]

    private static func dftBasis(for count: Int) -> DFTBasis {
        dftBasisLock.lock()
        defer { dftBasisLock.unlock() }
        if let cached = dftBasisCache[count] {
            return cached
        }
        let basis = DFTBasis(count: count)
        if count <= 1_024 {
            dftBasisCache[count] = basis
        }
        return basis
    }

    /// Weights the cycle's harmonics with a resonant magnitude response via a
    /// naive DFT (N ≤ 256, exact and fast enough for editor use). Raising the
    /// original two-pole section to half the selected pole count produces the
    /// requested 6/12/18/24 dB-per-octave asymptote while keeping two-pole
    /// projects bit-for-bit compatible below the self-oscillation threshold.
    /// The normalized cutoff maps exponentially onto harmonics 1..N/2.
    private static func filteredCycle(_ cycle: [Float], filter: WavetableFilterBank, cutoff: Double) -> [Float] {
        let count = cycle.count
        let maxHarmonic = count / 2
        guard maxHarmonic >= 1 else { return cycle }

        let basis = dftBasis(for: count)
        let cycleDoubles = cycle.map(Double.init)
        let clampedCutoff = min(1, max(0.01, cutoff))
        let cutoffHarmonic = pow(Double(maxHarmonic), clampedCutoff)
        let q = filter.effectiveQ
        // Notches above the last representable harmonic weigh nothing, so the
        // comb only runs as far as the cycle reaches.
        let notchCount = filter.audibleNotchCount(cutoff: clampedCutoff, frameSize: count)

        var cosines = [Double](repeating: 0, count: maxHarmonic + 1)
        var sines = [Double](repeating: 0, count: maxHarmonic + 1)
        let length = vDSP_Length(count)
        let normalization = 2.0 / Double(count)
        cycleDoubles.withUnsafeBufferPointer { cyclePtr in
            basis.cosines.withUnsafeBufferPointer { cosPtr in
                basis.sines.withUnsafeBufferPointer { sinPtr in
                    guard let cycleBase = cyclePtr.baseAddress,
                          let cosBase = cosPtr.baseAddress,
                          let sinBase = sinPtr.baseAddress else { return }
                    for harmonic in 1...maxHarmonic {
                        let rowOffset = harmonic * count
                        var sumCos = 0.0
                        var sumSin = 0.0
                        vDSP_dotprD(cycleBase, 1, cosBase + rowOffset, 1, &sumCos, length)
                        vDSP_dotprD(cycleBase, 1, sinBase + rowOffset, 1, &sumSin, length)
                        let weight = magnitudeResponse(
                            harmonic: Double(harmonic),
                            cutoff: cutoffHarmonic,
                            q: q,
                            type: filter.type,
                            poleCount: filter.poleCount,
                            notchCount: notchCount
                        )
                        cosines[harmonic] = normalization * sumCos * weight
                        sines[harmonic] = normalization * sumSin * weight
                    }
                }
            }
        }

        // A notch has nothing to self-oscillate at — injecting a sine at the
        // notch centre would be the exact opposite of the filter's job.
        let selfOscillation = filter.type == .notch ? 0 : max(0, (filter.resonance - 0.9) / 0.1)
        let oscillationHarmonic = min(maxHarmonic, max(1, Int(cutoffHarmonic.rounded())))
        let oscillationGain = selfOscillation * (1 + (0.5 * Double(filter.poleCount - 1)))

        var outputDoubles = [Double](repeating: 0, count: count)
        outputDoubles.withUnsafeMutableBufferPointer { outPtr in
            basis.cosines.withUnsafeBufferPointer { cosPtr in
                basis.sines.withUnsafeBufferPointer { sinPtr in
                    guard let outBase = outPtr.baseAddress,
                          let cosBase = cosPtr.baseAddress,
                          let sinBase = sinPtr.baseAddress else { return }
                    for harmonic in 1...maxHarmonic {
                        let rowOffset = harmonic * count
                        var cosWeight = cosines[harmonic]
                        var sinWeight = sines[harmonic]
                        vDSP_vsmaD(cosBase + rowOffset, 1, &cosWeight, outBase, 1, outBase, 1, length)
                        vDSP_vsmaD(sinBase + rowOffset, 1, &sinWeight, outBase, 1, outBase, 1, length)
                    }
                    if oscillationGain > 0 {
                        var oscGain = oscillationGain
                        vDSP_vsmaD(sinBase + oscillationHarmonic * count, 1, &oscGain, outBase, 1, outBase, 1, length)
                    }
                }
            }
        }
        var output = [Float](repeating: 0, count: count)
        vDSP_vdpsp(outputDoubles, 1, &output, 1, length)
        return output
    }

    private static func magnitudeResponse(
        harmonic: Double,
        cutoff: Double,
        q: Double,
        type: WavetableFilterBank.FilterType,
        poleCount: Int,
        notchCount: Int = 1
    ) -> Double {
        let poleExponent = Double(min(4, max(1, poleCount))) / 2.0
        if type == .notch {
            guard notchCount >= 1 else { return 1 }
            // A comb of notches at integer multiples of the cutoff. Each is
            // the biquad notch magnitude |1-r²|/√((1-r²)²+(r/q)²): unity away
            // from the centre, zero at it; q narrows the kerf and the pole
            // count deepens its flanks.
            var response = 1.0
            for step in 1...notchCount {
                let ratio = harmonic / (cutoff * Double(step))
                let oneMinusSquared = 1 - (ratio * ratio)
                let denominator = sqrt(pow(oneMinusSquared, 2) + pow(ratio / q, 2))
                let single = denominator > 0.000_001 ? abs(oneMinusSquared) / denominator : 0
                response *= pow(max(0, single), poleExponent)
            }
            return response
        }

        let ratio: Double = switch type {
            case .lowpass, .bandpass:
                harmonic / cutoff
            case .highpass:
                cutoff / harmonic
            case .notch:
                1
        }
        let denominator = sqrt(pow(1 - (ratio * ratio), 2) + pow(ratio / q, 2))
        let twoPoleResponse: Double = if denominator > 0.000_001 {
            switch type {
                case .lowpass, .highpass:
                    1 / denominator
                case .bandpass:
                    (ratio / q) / denominator
                case .notch:
                    1
            }
        } else {
            q
        }
        return pow(max(0, twoPoleResponse), poleExponent)
    }

    private static func resampledCycle(_ cycle: [Float], to size: Int) -> [Float] {
        guard cycle.count != size else { return cycle.map { min(1, max(-1, $0)) } }
        return (0..<size).map { index in
            let position = Double(index) * Double(cycle.count) / Double(size)
            let lower = Int(position) % cycle.count
            let upper = (lower + 1) % cycle.count
            let fraction = Float(position - floor(position))
            let value = cycle[lower] + ((cycle[upper] - cycle[lower]) * fraction)
            return min(1, max(-1, value))
        }
    }

    private static func generatedSingleFrame(waveform: ChipWaveform, frameSize: Int, duty: Double) -> [Float] {
        let clampedDuty = min(0.95, max(0.05, duty))
        return (0..<frameSize).map { index in
            let phase = Double(index) / Double(frameSize)
            switch waveform {
                case .pulse:
                    return phase < clampedDuty ? 1 : -1
                case .saw:
                    return Float((phase * 2) - 1)
                case .triangle:
                    return Float(1 - abs((phase * 4) - 2))
                case .custom:
                    return 0
            }
        }
    }

    /// An OCS-real "noise" bank: every frame is a *different* seeded random
    /// cycle. With Frame Scan walking the bank, the audible period becomes
    /// frameCount x frameSize samples stepped on the 50 Hz tick grid — the
    /// closest Paula gets to broadband noise from looped wavetable data (the
    /// removed `noise` oscillator repeated one cycle: a pitched buzz).
    public static func noiseBankFrames(frameCount: Int, frameSize: Int, seed: UInt64 = 0) -> [Float] {
        let safeFrameCount = max(1, frameCount)
        let safeFrameSize = max(16, frameSize) & ~1
        let bank = (0..<safeFrameCount).flatMap { frameIndex -> [Float] in
            let frameSeed = seed &+ (UInt64(frameIndex &+ 1) &* 0x9e37_79b9_7f4a_7c15)
            return (0..<safeFrameSize).map { WavetableNoise.whiteSample(index: $0, seed: frameSeed) }
        }
        return conditionedGeneratedBank(bank, frameCount: safeFrameCount, frameSize: safeFrameSize)
    }

    private static func normalizedFrame(_ frame: [Float], size: Int) -> [Float] {
        var result = Array(frame.prefix(size)).map { min(1, max(-1, $0)) }
        while result.count < size {
            result.append(0)
        }
        return result
    }

    /// Removes per-frame DC before the bank reaches either renderer. PWM is
    /// especially sensitive: an uncentered 10%/90% pulse carries almost full
    /// scale DC, which sounds much harsher than the intended changing pulse
    /// width and produces a large jump when the macro crosses the midpoint.
    /// A single common scale factor preserves the bank's relative loudness.
    private static func conditionedGeneratedBank(
        _ bank: [Float],
        frameCount: Int,
        frameSize: Int
    ) -> [Float] {
        guard frameCount > 0, frameSize > 0, bank.count == frameCount * frameSize else { return bank }
        var conditioned = bank
        var peak: Float = 0
        for frameIndex in 0..<frameCount {
            let start = frameIndex * frameSize
            let end = start + frameSize
            let mean = conditioned[start..<end].reduce(Float(0), +) / Float(frameSize)
            for sampleIndex in start..<end {
                conditioned[sampleIndex] -= mean
                peak = max(peak, abs(conditioned[sampleIndex]))
            }
        }
        guard peak > 1 else { return conditioned }
        let scale = Float(1) / peak
        return conditioned.map { $0 * scale }
    }

}

public enum WavetableNoise {
    public static func seed(for id: UUID) -> UInt64 {
        id.uuidString.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { hash, byte in
            (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
    }

    public static func whiteSample(index: Int, seed: UInt64 = 0) -> Float {
        var value = UInt64(bitPattern: Int64(index))
        value &+= seed
        value &+= 0x9e37_79b9_7f4a_7c15
        value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
        value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
        value ^= value >> 31
        let normalized = Double(value >> 11) / 9_007_199_254_740_992.0
        return Float((normalized * 2) - 1)
    }
}

public enum WavetableSynthPreset: String, CaseIterable, Identifiable, Sendable {
    case initPulse
    case narrowPulse
    case scannedNoise
    case slowPWM
    case squarePWM
    case vibratoLead
    case tremoloPulse
    case frameSweep
    case scanVibrato
    case resonantSweep
    case acidSquelch
    case ringBell
    case metalDrone
    case chipKick
    case noiseSnare
    case closedHat
    case noiseTick

    public var id: String { rawValue }

    public var title: String {
        switch self {
            case .initPulse:
                "Init Pulse"
            case .narrowPulse:
                "Narrow Pulse"
            case .scannedNoise:
                "Scanned Noise"
            case .slowPWM:
                "Slow PWM"
            case .squarePWM:
                "Square PWM"
            case .vibratoLead:
                "Vibrato Lead"
            case .tremoloPulse:
                "Tremolo Pulse"
            case .frameSweep:
                "Frame Sweep"
            case .scanVibrato:
                "Scan + Vibrato"
            case .resonantSweep:
                "Resonant Sweep"
            case .acidSquelch:
                "Acid Squelch"
            case .ringBell:
                "Ring Bell"
            case .metalDrone:
                "Metal Drone"
            case .chipKick:
                "Chip Kick"
            case .noiseSnare:
                "Noise Snare"
            case .closedHat:
                "Closed Hat"
            case .noiseTick:
                "Noise Tick"
        }
    }

    /// Groups presets for browsing (e.g. a picker menu); purely presentational.
    public enum Category: String, CaseIterable, Sendable {
        case basics = "Basics"
        case modulated = "Modulated"
        case resonant = "Resonant & Timbre"
        case percussion = "Percussion"
    }

    public var category: Category {
        switch self {
            case .initPulse, .narrowPulse, .scannedNoise:
                .basics
            case .slowPWM, .squarePWM, .vibratoLead, .tremoloPulse, .frameSweep, .scanVibrato:
                .modulated
            case .resonantSweep, .acidSquelch, .ringBell, .metalDrone:
                .resonant
            case .chipKick, .noiseSnare, .closedHat, .noiseTick:
                .percussion
        }
    }

    public func instrument(name: String) -> WavetableInstrument {
        switch self {
            case .initPulse:
                makeInstrument(name: name, waveform: .pulse, duty: 0.5)
            case .narrowPulse:
                makeInstrument(name: name, waveform: .pulse, duty: 0.18)
            case .scannedNoise:
                makeNoiseBankInstrument(name: name, frameCount: 32, frameSize: 128, seed: 0x4E42, outputLevel: 0.55)
            case .slowPWM:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    frameCount: 32,
                    outputLevel: 0.82,
                    // 0.625 Hz is exactly one 80-tick cycle at PAL 50 Hz, so
                    // the compiled macro loops without a frame-index seam.
                    pwm: WavetablePWMModulation(
                        isEnabled: true,
                        shape: .triangle,
                        rate: 0.625,
                        depth: 0.28,
                        delayDuration: 0.12,
                        fadeInDuration: 0.35
                    )
                )
            case .squarePWM:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    frameCount: 32,
                    outputLevel: 0.78,
                    // 0.78125 Hz is exactly one 64-tick cycle at PAL 50 Hz;
                    // the moderate depth keeps every bank step at <= 2 frames.
                    pwm: WavetablePWMModulation(
                        isEnabled: true,
                        shape: .sine,
                        rate: 0.78125,
                        depth: 0.26,
                        fadeInDuration: 0.2
                    )
                )
            case .vibratoLead:
                makeInstrument(
                    name: name,
                    waveform: .saw,
                    vibrato: WavetablePitchModulation(
                        isEnabled: true,
                        shape: .sine,
                        rate: 5.4,
                        depthSemitones: 0.22,
                        delayDuration: 0.12,
                        fadeInDuration: 0.25
                    )
                )
            case .tremoloPulse:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    tremolo: WavetableTremoloModulation(
                        isEnabled: true,
                        shape: .triangle,
                        rate: 6.0,
                        depth: 0.55,
                        delayDuration: 0.08,
                        fadeInDuration: 0.2
                    )
                )
            case .frameSweep:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    frameCount: 32,
                    outputLevel: 0.8,
                    frameScan: WavetableFrameScanModulation(
                        isEnabled: true,
                        shape: .triangle,
                        rate: 0.55,
                        depthFrames: 31,
                        delayDuration: 0.12,
                        fadeInDuration: 0.35
                    )
                )
            case .scanVibrato:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    frameCount: 32,
                    outputLevel: 0.76,
                    vibrato: WavetablePitchModulation(
                        isEnabled: true,
                        shape: .sine,
                        rate: 5.0,
                        depthSemitones: 0.16,
                        delayDuration: 0.1,
                        fadeInDuration: 0.2
                    ),
                    frameScan: WavetableFrameScanModulation(
                        isEnabled: true,
                        shape: .triangle,
                        rate: 0.9,
                        depthFrames: 31,
                        delayDuration: 0.15,
                        fadeInDuration: 0.3
                    )
                )
            case .resonantSweep:
                makeInstrument(
                    name: name,
                    waveform: .saw,
                    frameCount: 32,
                    outputLevel: 0.78,
                    timbre: WavetableTimbre(
                        filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 0.9, cutoffEnd: 0.08, resonance: 0.62)
                    ),
                    timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.9)
                )
            case .acidSquelch:
                makeInstrument(
                    name: name,
                    waveform: .saw,
                    frameCount: 32,
                    outputLevel: 0.76,
                    timbre: WavetableTimbre(
                        filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 0.72, cutoffEnd: 0.07, resonance: 0.78)
                    ),
                    timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.32),
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.02, decay: 0.42, sustain: 0.22)
                )
            case .ringBell:
                makeInstrument(
                    name: name,
                    waveform: .triangle,
                    frameCount: 32,
                    outputLevel: 0.72,
                    timbre: WavetableTimbre(
                        ringMod: WavetableRingModulation(isEnabled: true, harmonic: 5, depth: 0.9, sweepsAcrossBank: true)
                    ),
                    timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 1, endPosition: 0, duration: 0.9),
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 1.1, sustain: 0)
                )
            case .metalDrone:
                makeInstrument(
                    name: name,
                    waveform: .pulse,
                    frameCount: 32,
                    outputLevel: 0.7,
                    duty: 0.35,
                    timbre: WavetableTimbre(
                        filter: WavetableFilterBank(isEnabled: true, type: .bandpass, cutoffStart: 0.25, cutoffEnd: 0.75, resonance: 0.55),
                        ringMod: WavetableRingModulation(isEnabled: true, harmonic: 7, depth: 0.6, sweepsAcrossBank: true)
                    ),
                    frameScan: WavetableFrameScanModulation(isEnabled: true, shape: .triangle, rate: 0.4, depthFrames: 15)
                )
            case .chipKick:
                makeInstrument(
                    name: name,
                    waveform: .triangle,
                    outputLevel: 0.95,
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.22, sustain: 0),
                    pitchEnvelope: WavetablePitchEnvelope(isEnabled: true, startSemitones: 22, endSemitones: -6, duration: 0.16)
                )
            case .noiseSnare:
                makeNoiseBankInstrument(
                    name: name,
                    frameCount: 32,
                    frameSize: 128,
                    seed: 0x534E,
                    outputLevel: 0.62,
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.18, sustain: 0),
                    pitchEnvelope: WavetablePitchEnvelope(isEnabled: true, startSemitones: 5, endSemitones: -4, duration: 0.12)
                )
            case .closedHat:
                makeNoiseBankInstrument(
                    name: name,
                    frameCount: 16,
                    frameSize: 64,
                    seed: 0x4841,
                    outputLevel: 0.38,
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.06, sustain: 0),
                    pitchEnvelope: WavetablePitchEnvelope(isEnabled: true, startSemitones: 8, endSemitones: 1, duration: 0.04)
                )
            case .noiseTick:
                makeNoiseBankInstrument(
                    name: name,
                    frameCount: 8,
                    frameSize: 64,
                    seed: 0x544B,
                    outputLevel: 0.45,
                    amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.055, sustain: 0)
                )
        }
    }

    /// The scanned-noise-bank recipe shared by every noise-flavoured preset:
    /// a custom bank of distinct random cycles plus a full-depth saw Frame
    /// Scan whose rate advances exactly one bank frame per PAL tick
    /// (50 / frameCount Hz), so consecutive 20 ms slices play different
    /// cycles — OCS-real pseudo-noise instead of the old pitched buzz.
    private func makeNoiseBankInstrument(
        name: String,
        frameCount: Int,
        frameSize: Int,
        seed: UInt64,
        outputLevel: Double,
        amplitudeEnvelope: WavetableAmplitudeEnvelope = WavetableAmplitudeEnvelope(),
        pitchEnvelope: WavetablePitchEnvelope = WavetablePitchEnvelope()
    ) -> WavetableInstrument {
        WavetableInstrument(
            name: name,
            waveform: .custom,
            frameCount: frameCount,
            frameSize: frameSize,
            frames: WavetableEditor.noiseBankFrames(frameCount: frameCount, frameSize: frameSize, seed: seed),
            outputLevel: outputLevel,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(
                    isEnabled: true,
                    shape: .saw,
                    rate: 50.0 / Double(frameCount),
                    depthFrames: Double(frameCount - 1)
                ),
                amplitudeEnvelope: amplitudeEnvelope,
                pitchEnvelope: pitchEnvelope
            )
        )
    }

    private func makeInstrument(
        name: String,
        waveform: ChipWaveform,
        frameCount: Int = 1,
        frameSize: Int = 64,
        outputLevel: Double = 1,
        duty: Double = 0.5,
        timbre: WavetableTimbre = WavetableTimbre(),
        pwm: WavetablePWMModulation = WavetablePWMModulation(),
        vibrato: WavetablePitchModulation = WavetablePitchModulation(),
        frameScan: WavetableFrameScanModulation = WavetableFrameScanModulation(),
        timbreSweep: WavetableTimbreSweep = WavetableTimbreSweep(),
        tremolo: WavetableTremoloModulation = WavetableTremoloModulation(),
        amplitudeEnvelope: WavetableAmplitudeEnvelope = WavetableAmplitudeEnvelope(),
        pitchEnvelope: WavetablePitchEnvelope = WavetablePitchEnvelope()
    ) -> WavetableInstrument {
        WavetableInstrument(
            name: name,
            waveform: waveform,
            frameCount: frameCount,
            frameSize: frameSize,
            outputLevel: outputLevel,
            duty: duty,
            timbre: timbre,
            synthProgram: WavetableSynthProgram(
                pwm: pwm,
                vibrato: vibrato,
                frameScan: frameScan,
                timbreSweep: timbreSweep,
                tremolo: tremolo,
                amplitudeEnvelope: amplitudeEnvelope,
                pitchEnvelope: pitchEnvelope
            )
        )
    }
}
