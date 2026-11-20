import Foundation

/// The transfer with Cornucopia-native modulation on top: every change is a
/// regular instrument, song-bank or pattern setting the editor shows and
/// edits. Notes, timing and the Hippel sample material stay as transferred.
enum EnchantedLandRemix {
    struct Result {
        var song: PaulincheSong
        var report: [String]
    }

    private static let arps = [HippelProgramKey(envelope: 8, frequency: 8), .init(envelope: 8, frequency: 9), .init(envelope: 8, frequency: 11)]
    private static let glassLines = [HippelProgramKey(envelope: 2, frequency: 2), .init(envelope: 6, frequency: 2),
                                     .init(envelope: 13, frequency: 2), .init(envelope: 14, frequency: 2)]
    private static let boomDrum = HippelProgramKey(envelope: 0, frequency: 0)
    private static let lowBoom = HippelProgramKey(envelope: 3, frequency: 3)
    private static let snares = [HippelProgramKey(envelope: 1, frequency: 1), .init(envelope: 12, frequency: 1)]
    private static let chiffLead = HippelProgramKey(envelope: 7, frequency: 7)
    private static let longLeads = [HippelProgramKey(envelope: 9, frequency: 10), .init(envelope: 10, frequency: 13)]

    static func make(from transfer: HippelSongTransfer.Result, ids: inout DeterministicIDs) throws -> Result {
        var song = transfer.song
        song.title = "Enchanted Land (Jochen Hippel) - Cornucopia Remix"
        var report: [String] = []
        let positionTicks = positionStartTicks(song)

        func indices(_ programs: [HippelProgramKey]) -> [Int] {
            transfer.instruments.indices.filter { programs.contains(transfer.instruments[$0].program) }
        }
        func editWavetable(_ index: Int, _ edit: (inout WavetableInstrument) -> Void) {
            guard case var .wavetable(instrument) = song.instruments[index] else { return }
            edit(&instrument)
            song.instruments[index] = .wavetable(instrument)
        }

        // Acid arps: the Hippel window feeds a 32-frame resonant low-pass bank
        // whose cutoff the song timeline opens and closes in eight-position waves.
        let acidRide = rideCurve(positions: positionTicks) { position in
            let wave = 0.5 - 0.5 * cos(2 * Double.pi * Double(position) / 8)
            let fadeOut = position >= 82 ? max(0.1, 1 - Double(position - 82) / 15) : 1
            return (0.04 + 0.96 * wave) * fadeOut
        }
        for index in indices(arps) {
            editWavetable(index) { instrument in
                let source = frame(min(3, instrument.frameCount - 1), of: instrument)
                let bank = (0..<WavetableInstrument.maxFrameCount).flatMap { step -> [Float] in
                    let cutoff = 0.7 * pow(16 / 0.7, Double(step) / Double(WavetableInstrument.maxFrameCount - 1))
                    return balanced(resonantLowpass(source, cutoffHarmonic: cutoff, resonance: 3.2), like: source)
                }
                instrument = rebanked(instrument, frames: bank, frameCount: WavetableInstrument.maxFrameCount)
                instrument.name = instrument.name.replacingOccurrences(of: "Arp", with: "Acid Arp")
                instrument.synthProgram.timbreSweep = WavetableTimbreSweep(isEnabled: true, startPosition: 0.1, endPosition: 0.9,
                                                                           duration: 1.2, loopMode: .pingPong)
            }
            song.bankModulations.append(SongBankModulation(instrumentID: song.instruments[index].id, points: acidRide.map {
                .init(id: ids.next(), tick: $0.tick, position: $0.position)
            }))
        }
        report.append("Acid arps: 32-frame resonant low-pass bank (cutoff 0.7-16 harmonics, Q 3.2), song ride over eight-position waves, closing in the fade-out")

        // The glass line drifts through its whole slide bank over minutes
        // instead of restarting the scan at every position.
        let glassRide = rideCurve(positions: positionTicks) { position in
            position < 22 ? Double(position) / 21 : 0.5 + 0.5 * cos(2 * Double.pi * Double(position - 22) / 12)
        }
        for index in indices(glassLines) {
            song.bankModulations.append(SongBankModulation(instrumentID: song.instruments[index].id, points: glassRide.map {
                .init(id: ids.next(), tick: $0.tick, position: $0.position)
            }))
        }
        report.append("Glass line family: song-wide bank drift, one sweep through the intro, then a twelve-position wave")

        for index in indices([boomDrum]) {
            editWavetable(index) { $0.synthProgram.pitchEnvelope = WavetablePitchEnvelope(isEnabled: true, startSemitones: 7, endSemitones: 0, duration: 0.07) }
        }
        for index in indices([lowBoom]) {
            editWavetable(index) { $0.synthProgram.pitchEnvelope = WavetablePitchEnvelope(isEnabled: true, startSemitones: 12, endSemitones: 0, duration: 0.05) }
        }
        for index in indices(snares) {
            guard case var .sample(snare) = song.instruments[index] else { continue }
            snare.variance = InstrumentVariance(pitchCents: 30, volumePercent: 12)
            song.instruments[index] = .sample(snare)
        }
        report.append("Drums: +7 st/70 ms pitch punch on the boom drums, +12 st/50 ms on the low boom, +/-30 cent and 12 % variance on the snares")

        for index in indices([chiffLead]) {
            editWavetable(index) { instrument in
                let bank = (0..<instrument.frameCount).flatMap { ringModulated(frame($0, of: instrument), harmonic: 3, depth: 0.55) }
                instrument = rebanked(instrument, frames: bank, frameCount: instrument.frameCount)
                instrument.name = "Ring Chiff Lead"
                instrument.synthProgram.pitchEnvelope = WavetablePitchEnvelope(isEnabled: true, startSemitones: 1, endSemitones: 0, duration: 0.03)
            }
        }
        report.append("Chiff lead: third-harmonic ring modulation (55 %) baked into its slide frames, 30 ms pitch blip")

        for index in indices(longLeads) {
            editWavetable(index) { instrument in
                instrument.synthProgram.vibrato = WavetablePitchModulation(isEnabled: true, shape: .sine, rate: 5.5, depthSemitones: 0.35,
                                                                           delayDuration: 0.25, fadeInDuration: 0.6)
                instrument.synthProgram.frameScan = WavetableFrameScanModulation(isEnabled: true, shape: .sine, rate: 0.6,
                                                                             depthFrames: Double(instrument.frameCount - 1) * 0.16)
            }
        }
        report.append("Long leads: delayed 0.35 st vibrato fading in over 0.6 s, 0.6 Hz frame-scan shimmer across a sixth of the slide bank")

        return Result(song: song, report: report)
    }

    // MARK: - Song timeline

    private static func positionStartTicks(_ song: PaulincheSong) -> [Int] {
        var ticks: [Int] = []
        var tick = 0
        for order in song.orders {
            ticks.append(tick)
            let rows = song.patterns.first { $0.id == order.patternID }?.rows.count ?? 0
            tick += rows * song.speed * order.repeatCount
        }
        return ticks
    }

    private static func rideCurve(positions: [Int], value: (Int) -> Double) -> [(tick: Int, position: Double)] {
        positions.enumerated().map { ($0.element, min(1, max(0, value($0.offset)))) }
    }

    // MARK: - Bank baking

    private static func frame(_ index: Int, of instrument: WavetableInstrument) -> [Float] {
        let start = index * instrument.frameSize
        return Array(instrument.frames[start..<(start + instrument.frameSize)])
    }

    private static func rebanked(_ instrument: WavetableInstrument, frames: [Float], frameCount: Int) -> WavetableInstrument {
        WavetableInstrument(
            id: instrument.id, name: instrument.name, color: instrument.color, waveform: .custom,
            frameCount: frameCount, frameSize: instrument.frameSize, frames: frames,
            outputLevel: instrument.outputLevel, synthProgram: instrument.synthProgram,
            variance: instrument.variance, attack: instrument.attack,
            octaveOffset: instrument.octaveOffset, fineTuneCents: instrument.fineTuneCents)
    }

    /// Filtering the cycle's harmonics keeps every frame perfectly periodic,
    /// so the bank loops on Paula without a seam.
    private static func resonantLowpass(_ cycle: [Float], cutoffHarmonic: Double, resonance: Double) -> [Float] {
        let count = cycle.count
        var output = [Float](repeating: 0, count: count)
        for harmonic in 1...(count / 2) {
            var real = 0.0
            var imaginary = 0.0
            for (index, sample) in cycle.enumerated() {
                let angle = -2 * Double.pi * Double(harmonic * index) / Double(count)
                real += Double(sample) * cos(angle)
                imaginary += Double(sample) * sin(angle)
            }
            let ratio = Double(harmonic) / cutoffHarmonic
            let responseReal = 1 - ratio * ratio
            let responseImaginary = ratio / resonance
            let denominator = responseReal * responseReal + responseImaginary * responseImaginary
            let filteredReal = (real * responseReal + imaginary * responseImaginary) / denominator
            let filteredImaginary = (imaginary * responseReal - real * responseImaginary) / denominator
            let weight = harmonic == count / 2 ? 1.0 : 2.0
            for index in 0..<count {
                let angle = 2 * Double.pi * Double(harmonic * index) / Double(count)
                output[index] += Float(weight * (filteredReal * cos(angle) - filteredImaginary * sin(angle)) / Double(count))
            }
        }
        return output
    }

    private static func ringModulated(_ cycle: [Float], harmonic: Int, depth: Double) -> [Float] {
        let ringed = cycle.enumerated().map { index, sample in
            sample * Float((1 - depth) + depth * sin(2 * Double.pi * Double(harmonic * index) / Double(cycle.count)))
        }
        return balanced(ringed, like: cycle)
    }

    private static func balanced(_ cycle: [Float], like reference: [Float]) -> [Float] {
        let peak = cycle.map(abs).max() ?? 0
        let target = min(0.99, reference.map(abs).max() ?? 0)
        guard peak > 0.000_1 else { return cycle }
        return cycle.map { $0 * target / peak }
    }
}
