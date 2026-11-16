import Foundation

// Compile alongside Sources/PaulincheCore/*.swift. Uses the built-in
// song-wide bank timeline; no external samples, hidden voices, or offline effects.
@main
enum VectorFlightStudy {
    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("compose-vector-flight: \(error.localizedDescription)\n".utf8))
            Foundation.exit(1)
        }
    }

    static func run() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--help"] || arguments == ["-h"] {
            print("Usage: compose-vector-flight [OUTPUT.paulinche]")
            print("Writes the deterministic four-channel, 38.4-second OCS study.")
            return
        }
        guard arguments.count <= 1, arguments.first?.hasPrefix("-") != true else {
            FileHandle.standardError.write(Data("Usage: compose-vector-flight [OUTPUT.paulinche]\n".utf8))
            Foundation.exit(2)
        }
        let destination = arguments.first ?? "Studies/VectorFlight/Vector Flight.paulinche"
        let song = make()
        let data = try PaulincheProjectCodec.encode(song)
        let decoded = try PaulincheProjectCodec.decode(data)
        precondition(decoded == song)
        try data.write(to: URL(fileURLWithPath: destination), options: .atomic)
        print("Saved \(destination): 4 channels, 384 rows, 1920 PAL ticks, 38.4 seconds")
    }

    static func make() -> PaulincheSong {
        var patterns = (0..<6).map {
            Pattern(id: $0, name: ["Launch", "Vector A", "Vector B", "Ion field", "Return", "Home vector"][$0])
        }
        let roots = [
            [40, 40, 36, 35], // E minor pedal, C, B dominant.
            [40, 36, 38, 35],
            [40, 43, 36, 35],
            [45, 40, 36, 35],
            [40, 36, 38, 35],
            [36, 38, 35, 40],
        ]
        var previousArpeggioRoot: Int?
        for section in 0..<6 {
            for bar in 0..<4 {
                let root = roots[section][bar]
                bass(&patterns[section], bar: bar, root: root, section: section)
                arpeggio(&patterns[section], bar: bar, root: root, section: section,
                         triggerChord: previousArpeggioRoot != root)
                previousArpeggioRoot = root
                percussion(&patterns[section], bar: bar, section: section)
            }
        }

        // Original motif: beat-anchored leap followed by a descending answer.
        // Each tuple is (row within bar, MIDI note, duration in rows).
        let theme: [[(Int, Int, Int)]] = [
            [(0, 71, 3), (4, 76, 3), (8, 74, 2), (10, 71, 2), (12, 67, 3)],
            [(0, 67, 3), (4, 72, 3), (8, 71, 2), (10, 67, 2), (12, 64, 3)],
            [(0, 69, 3), (4, 74, 3), (8, 72, 2), (10, 69, 2), (12, 66, 3)],
            [(0, 66, 3), (4, 71, 3), (8, 69, 2), (10, 66, 2), (12, 63, 3)],
        ]
        for bar in 0..<4 {
            for (row, pitch, length) in theme[bar] {
                lead(&patterns[1], row: bar * 16 + row, pitch: pitch, length: length)
                lead(&patterns[4], row: bar * 16 + row, pitch: pitch, length: length, volume: 58)
            }
        }
        let answer: [[(Int, Int, Int)]] = [
            [(0, 76, 5), (6, 74, 2), (8, 71, 3), (12, 67, 3)],
            [(0, 74, 3), (4, 71, 3), (8, 67, 2), (10, 69, 2), (12, 71, 3)],
            [(0, 72, 5), (6, 71, 2), (8, 67, 3), (12, 64, 3)],
            [(0, 66, 3), (4, 69, 3), (8, 71, 3), (12, 75, 2), (14, 71, 2)],
        ]
        for bar in 0..<4 {
            for (row, pitch, length) in answer[bar] {
                lead(&patterns[2], row: bar * 16 + row, pitch: pitch, length: length)
            }
        }
        // Sparse launch leaves room to hear the PWM bank and drum transients.
        lead(&patterns[0], row: 32, pitch: 64, length: 5, volume: 46)
        lead(&patterns[0], row: 40, pitch: 67, length: 5, volume: 48)
        lead(&patterns[0], row: 48, pitch: 66, length: 5, volume: 49)
        lead(&patterns[0], row: 56, pitch: 63, length: 5, volume: 50)

        // Filtered bass and ring-bank counterline replace, rather than add to,
        // the existing voices in the contrasting four bars.
        for (bar, pitches) in [[69, 72, 76], [67, 71, 74], [64, 67, 72], [63, 66, 71]].enumerated() {
            for (index, pitch) in pitches.enumerated() {
                lead(&patterns[3], row: bar * 16 + index * 4, pitch: pitch, length: 4, volume: 48, instrument: 7)
            }
        }
        for (bar, pitches) in [[72, 71, 67, 64], [74, 72, 69, 66], [75, 74, 71, 63]].enumerated() {
            for (index, pitch) in pitches.enumerated() {
                lead(&patterns[5], row: bar * 16 + index * 4, pitch: pitch, length: 3, volume: 57)
            }
        }
        // Final E-minor hit and a real silence, so a single pass ends cleanly.
        for channel in 0..<4 {
            for row in 48..<64 { patterns[5].rows[row].cells[channel] = PatternCell() }
        }
        put(&patterns[5], 48, 0, 40, 0, 58)
        put(&patterns[5], 48, 2, 64, 2, arpeggioVolume(26, staticChord: true),
            EffectCommand(code: "0", argument: 0x37))
        put(&patterns[5], 48, 3, 36, 3, 64)
        lead(&patterns[5], row: 48, pitch: 76, length: 7, volume: 60)
        for row in 49..<56 { patterns[5].rows[row].cells[2].effect = EffectCommand(code: "0", argument: 0x37) }
        for row in 52..<56 { patterns[5].rows[row].cells[0].volume = UInt8((56 - row) * 9) }
        for channel in 0..<4 {
            patterns[5].rows[56].cells[channel] = PatternCell(volume: 0, effect: EffectCommand(code: "I"))
        }

        let patches = instruments()
        // Faster, wider motion with short open holds. The close from ticks
        // 280 to 440 and the following opening both cross pattern boundaries.
        // This remains a song timeline, independent of all chord attacks.
        let points: [(Int, Double, Bool)] = [
            (0, 0, false), (240, 1, true), (280, 1, false),
            (440, 0.04, false), (680, 1, true), (720, 1, false),
            (920, 0, true), (1280, 0, false), (1520, 1, true),
            (1560, 1, false), (1720, 0.04, false), (1840, 0.85, true)
        ]
        let ride = SongBankModulation(instrumentID: patches[1].id, points: points.enumerated().map { index, point in
            .init(id: UUID(uuidString: String(format: "56454354-4F52-4D4F-4453-%012d", index + 1))!,
                  tick: point.0, position: point.1, hold: point.2)
        })
        return PaulincheSong(title: "Vector Flight - Four-Voice OCS Study", channelCount: 4,
                             tempo: 125, speed: 5, groove: [5, 5],
                             orders: patterns.map { OrderEntry(patternID: $0.id) },
                             patterns: patterns, instruments: patches, bankModulations: [ride])
    }

    static func bass(_ pattern: inout Pattern, bar: Int, root: Int, section: Int) {
        let start = bar * 16
        let notes = [(0, root), (3, root), (6, root + 12), (8, root), (11, root + 7), (14, root + 12)]
        for (row, pitch) in notes {
            put(&pattern, start + row, 0, pitch, section == 3 ? 6 : 0, row == 0 || row == 8 ? 56 : 43)
            if row + 2 < 16 { pattern.rows[start + row + 2].cells[0].volume = 19 }
        }
    }

    static func arpeggio(_ pattern: inout Pattern, bar: Int, root: Int, section: Int,
                         triggerChord: Bool) {
        let start = bar * 16
        let major = [35, 36, 38, 43].contains(root)
        let argument: UInt8 = major ? 0x47 : 0x37
        // Root, third, fifth cycle at the actual 50 Hz tick grid. Reassert 0xy
        // on following rows because this effect has row scope.
        for row in 0..<16 {
            pattern.rows[start + row].cells[2].effect = EffectCommand(code: "0", argument: argument)
        }
        // Let the bank and envelope sustain until the actual chord changes.
        // No half-bar retriggers or intervening volume dips.
        if triggerChord {
            put(&pattern, start, 2, root + 24, section == 3 ? 2 : 1,
                arpeggioVolume(section == 0 ? 27 : 23, staticChord: section == 3),
                EffectCommand(code: "0", argument: argument))
        }
    }

    static func arpeggioVolume(_ reference: Int, staticChord: Bool = false) -> UInt8 {
        // Split +7 dB across instrument gain and tracker volume so neither
        // exceeds Paula's range. Integer volume steps quantize the nominal gain.
        let originalGain = staticChord ? 0.50 : 0.54
        let gain = pow(10.0, 7.0 / 20.0)
        return UInt8(min(64, Int((Double(reference) * originalGain * gain / 0.90).rounded())))
    }

    static func percussion(_ pattern: inout Pattern, bar: Int, section: Int) {
        let start = bar * 16
        // One Paula channel: hats are deliberately absent on kick/snare rows.
        for row in [0, 8, 10] { put(&pattern, start + row, 3, 36, 3, row == 10 ? 48 : 64) }
        for row in [4, 12] { put(&pattern, start + row, 3, 53, 4, 64) }
        for row in [2, 6, 9, 14] {
            if section != 0 || bar > 0 { put(&pattern, start + row, 3, 62, 5, row == 9 ? 36 : 48) }
        }
        if bar == 3 {
            put(&pattern, start + 13, 3, 53, 4, 32)
            put(&pattern, start + 14, 3, 55, 4, 42)
            put(&pattern, start + 15, 3, 57, 4, 54)
        }
    }

    static func lead(_ pattern: inout Pattern, row: Int, pitch: Int, length: Int,
                     volume: UInt8 = 55, instrument: Int = 8) {
        put(&pattern, row, 1, pitch, instrument, volume)
        let releaseRow = row + length
        if releaseRow < pattern.rows.count {
            pattern.rows[releaseRow].cells[1] = PatternCell(effect: EffectCommand(code: "I"))
        }
    }

    static func put(_ pattern: inout Pattern, _ row: Int, _ channel: Int, _ pitch: Int,
                    _ instrument: Int, _ volume: UInt8, _ effect: EffectCommand? = nil) {
        pattern.rows[row].cells[channel] = PatternCell(note: Note(midiNote: pitch), instrument: instrument,
                                                      volume: volume, effect: effect)
    }

    static func instruments() -> [Instrument] {
        var bass = WavetableSynthPreset.narrowPulse.instrument(name: "01 - Pulse engine bass")
        bass.outputLevel = 0.72
        var arp = WavetableInstrument(
            name: "02 - Vector filter-ring arp", waveform: .pulse,
            frameCount: 32, frameSize: 32, outputLevel: 0.90, duty: 0.28,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass,
                    cutoffStart: 0.04, cutoffEnd: 0.90, resonance: 0.74),
                ringMod: WavetableRingModulation(isEnabled: true, harmonic: 3,
                    depth: 0.75, sweepsAcrossBank: true)
            ),
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(isEnabled: false, startPosition: 0,
                    endPosition: 1, duration: 1.6, beatSyncDuration: 4, loopMode: .pingPong),
                amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true,
                    decay: 0.10, sustain: 0.8, release: 0.04),
                timbreClock: .note
            )
        )
        // Ring modulation reduced the open end by almost 9 dB. Match each
        // cycle's peak in the stored bank, preserving its harmonic shape and
        // the existing note dynamics without adding Amiga runtime work.
        for frameIndex in 0..<arp.frameCount {
            let frame = WavetableEditor.frame(at: frameIndex, in: arp)!
            WavetableEditor.setFrame(WavetableEditor.transformedFrame(frame, using: .normalize),
                                    at: frameIndex, in: &arp)
        }
        var staticChord = WavetableInstrument(name: "03 - Narrow chord", frameSize: 32, outputLevel: 0.90, duty: 0.25)
        staticChord.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, decay: 0.6, sustain: 0.35)
        let kick = punchKick()
        let snare = crackSnare()
        let hat = WavetableSynthPreset.closedHat.instrument(name: "06 - Scanned noise hat")
        var acid = WavetableSynthPreset.acidSquelch.instrument(name: "07 - Filter-bank bass")
        acid.synthProgram.timbreSweep.duration = 0.16
        acid.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, decay: 0.18, sustain: 0.15)
        var bell = resized(WavetableSynthPreset.ringBell.instrument(name: "08 - Ring-bank response"), size: 32)
        bell.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, decay: 0.32, sustain: 0, release: 0.04)
        bell.synthProgram.timbreSweep.duration = 0.28
        var lead = WavetableInstrument(name: "09 - Flight lead", waveform: .pulse, frameSize: 32,
                                      outputLevel: 0.73, duty: 0.375,
                                      timbre: WavetableTimbre(filter: WavetableFilterBank(isEnabled: true, type: .lowpass,
                                                                                       cutoffStart: 0.72, cutoffEnd: 0.72, resonance: 0.25)))
        lead.synthProgram.vibrato = WavetablePitchModulation(isEnabled: true, rate: 5, depthSemitones: 0.18,
                                                           delayDuration: 0.16, fadeInDuration: 0.16)
        lead.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, attack: 0,
                                                                       decay: 0.12, sustain: 0.72, release: 0.06)
        return [bass, arp, staticChord, kick, snare, hat, acid, bell, lead].enumerated().map { index, value in
            var patch = value
            patch.id = UUID(uuidString: String(format: "56454354-4F52-464C-4947-%012d", index + 1))!
            return .wavetable(patch)
        }
    }

    static func punchKick() -> WavetableInstrument {
        let size = 128
        let body = (0..<size).map { index -> Float in
            let phase = 2 * Double.pi * Double(index) / Double(size)
            return Float((sin(phase) + 0.18 * sin(2 * phase)) / 1.05)
        }
        var patch = WavetableInstrument(name: "04 - Vector punch kick", waveform: .custom,
                                       frameSize: size, frames: body, outputLevel: 1)
        patch.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true, decay: 0.18, sustain: 0)
        patch.synthProgram.pitchEnvelope = WavetablePitchEnvelope(
            isEnabled: true, startSemitones: 0, endSemitones: -3, duration: 0.14)
        patch.attack = drumAttack(kick: true)
        return patch
    }

    static func crackSnare() -> WavetableInstrument {
        let source = WavetableSynthPreset.noiseSnare.instrument(name: "Snare bank source")
        // A membrane component and mild baked saturation put weight beneath
        // the scanned wire noise. This is bank data, never an OCS mixer.
        let body = source.frames.enumerated().map { index, noise -> Float in
            let phase = 2 * Double.pi * Double(index % source.frameSize) / Double(source.frameSize)
            return Float(tanh(1.3 * (0.78 * Double(noise) + 0.46 * sin(phase))))
        }
        var patch = WavetableInstrument(name: "05 - Vector crack snare", waveform: .custom,
                                       frameCount: source.frameCount, frameSize: source.frameSize,
                                       frames: body, outputLevel: 1, synthProgram: source.synthProgram)
        patch.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true, decay: 0.13, sustain: 0)
        patch.synthProgram.pitchEnvelope = WavetablePitchEnvelope(
            isEnabled: true, startSemitones: 1, endSemitones: -1, duration: 0.08)
        patch.attack = drumAttack(kick: false)
        return patch
    }

    static func drumAttack(kick: Bool) -> WavetableAttack {
        let sampleRate = 22_050.0
        let duration = kick ? 0.024 : 0.060
        var seed: UInt64 = kick ? 0x56464B49 : 0x5646534E
        var phase = 0.0
        var low = 0.0
        var highLow = 0.0
        let lowCoefficient = 1 - exp(-2 * Double.pi * (kick ? 1600 : 5800) / sampleRate)
        let highCoefficient = 1 - exp(-2 * Double.pi * 600 / sampleRate)
        let frames = (0..<Int((sampleRate * duration).rounded())).map { index -> Float in
            let seconds = Double(index) / sampleRate
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let noise = Double(seed >> 11) / 9_007_199_254_740_992.0 * 2 - 1
            low += lowCoefficient * (noise - low)
            highLow += highCoefficient * (low - highLow)
            let fadeIn = min(1, seconds / 0.0005)
            let value: Double
            if kick {
                let frequency = 66 + 220 * exp(-seconds / 0.0045)
                phase += 2 * Double.pi * frequency / sampleRate
                let body = 0.87 * sin(phase) * exp(-seconds / 0.08)
                let beater = (0.15 * low + 0.11 * sin(2 * Double.pi * 1350 * seconds))
                    * exp(-seconds / 0.0025)
                value = tanh(1.3 * (body + beater))
            } else {
                let membrane = (0.46 * sin(2 * Double.pi * 185 * seconds)
                                + 0.20 * sin(2 * Double.pi * 330 * seconds)) * exp(-seconds / 0.043)
                let wire = 1.25 * (low - highLow) * exp(-seconds / 0.065)
                value = tanh(1.8 * (membrane + wire))
            }
            return Float(value * fadeIn)
        }
        return WavetableAttack(
            id: UUID(uuidString: kick ? "56454354-4F52-464C-4154-000000000004"
                                    : "56454354-4F52-464C-4154-000000000005")!,
            name: kick ? "Synth beater and pitch drop" : "Synth membrane and wire crack",
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: sampleRate, channelCount: 1),
            frames: frames, source: SampleSource(kind: .created),
            rootNote: Note(midiNote: kick ? 36 : 53)!, crossfadeCycles: 1)
    }

    static func resized(_ source: WavetableInstrument, size: Int) -> WavetableInstrument {
        // Rebuild periodic banks at their final target resolution, rather than
        // relying on the exporter's high-note downsampling.
        WavetableInstrument(id: source.id, name: source.name, waveform: source.waveform,
                            frameCount: source.frameCount, frameSize: size,
                            outputLevel: source.outputLevel, duty: source.duty,
                            timbre: source.timbre, synthProgram: source.synthProgram)
    }
}
