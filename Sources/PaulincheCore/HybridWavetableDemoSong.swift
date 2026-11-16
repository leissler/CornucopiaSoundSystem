import Foundation

public enum HybridDemoAttackRole: String, CaseIterable, Sendable {
    case bass
    case piano
    case tines
    case pluck
    case bell
    case kick
    case snare
    case hat
}

/// A complete, typed attack bank keeps the song generator independent from
/// filesystem layout while guaranteeing that every showcased patch is hybrid.
public struct HybridDemoAttackBank: Equatable, Sendable {
    private var attacks: [HybridDemoAttackRole: WavetableAttack]

    public init?(attacks: [HybridDemoAttackRole: WavetableAttack]) {
        guard HybridDemoAttackRole.allCases.allSatisfy({ attacks[$0] != nil }) else { return nil }
        self.attacks = attacks
    }

    public subscript(role: HybridDemoAttackRole) -> WavetableAttack {
        attacks[role]!
    }

    public var count: Int { attacks.count }
}

/// A deterministic four-channel composition that contrasts short PCM
/// transients with sustained, animated wavetable bodies.
public enum HybridWavetableDemoSong {
    private enum InstrumentIndex {
        static let bass = 0
        static let piano = 1
        static let tines = 2
        static let pluck = 3
        static let bell = 4
        static let kick = 5
        static let snare = 6
        static let hat = 7
    }

    public static func make(attacks: HybridDemoAttackBank) -> PaulincheSong {
        let instruments = makeInstruments(attacks: attacks)
        let patterns = [
            slapIntoMotion(),
            koraGlass(),
            tinesHorizon(),
            hybridRelay(),
        ]
        return PaulincheSong(
            title: "Hybrid Transient Showcase",
            channelCount: 4,
            tempo: 118,
            speed: 6,
            groove: [6, 6, 7, 5],
            orders: patterns.map { OrderEntry(patternID: $0.id) },
            patterns: patterns,
            instruments: instruments
        )
    }

    private static func makeInstruments(attacks: HybridDemoAttackBank) -> [Instrument] {
        var bass = WavetableSynthPreset.slowPWM.instrument(name: "Slap Motion Bass")
        bass.attack = attacks[.bass]
        bass.outputLevel = 0.76
        bass.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.32,
            sustain: 0.62,
            release: 0.12
        )
        bass.variance.bankStartFrames = 2
        bass.variance.scanPhasePercent = 10

        var piano = WavetableSynthPreset.resonantSweep.instrument(name: "Piano Resonance Body")
        piano.attack = attacks[.piano]
        piano.outputLevel = 0.62
        piano.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.8,
            sustain: 0.34,
            release: 0.35
        )

        var tines = WavetableSynthPreset.scanVibrato.instrument(name: "Tines Vector Pad")
        tines.attack = attacks[.tines]
        tines.outputLevel = 0.58
        tines.synthProgram.tremolo = WavetableTremoloModulation(
            isEnabled: true,
            shape: .triangle,
            rate: 2.5,
            depth: 0.16,
            delayDuration: 0.2,
            fadeInDuration: 0.45
        )
        tines.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.55,
            sustain: 0.52,
            release: 0.4
        )

        var pluck = WavetableSynthPreset.acidSquelch.instrument(name: "Kora Squelch Pluck")
        pluck.attack = attacks[.pluck]
        pluck.outputLevel = 0.64
        pluck.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.48,
            sustain: 0.18,
            release: 0.14
        )
        pluck.variance.bankStartFrames = 3

        var bell = WavetableSynthPreset.ringBell.instrument(name: "Music Box Ring Body")
        bell.attack = attacks[.bell]
        bell.outputLevel = 0.55
        bell.synthProgram.amplitudeEnvelope.release = 0.3

        var kick = WavetableSynthPreset.chipKick.instrument(name: "909 Chip-Core Kick")
        kick.attack = attacks[.kick]
        kick.outputLevel = 0.78

        var snare = WavetableSynthPreset.noiseSnare.instrument(name: "909 Noise-Core Snare")
        snare.attack = attacks[.snare]
        snare.outputLevel = 0.56

        var hat = WavetableSynthPreset.closedHat.instrument(name: "909 Bit-Core Hat")
        hat.attack = attacks[.hat]
        hat.outputLevel = 0.34

        return [bass, piano, tines, pluck, bell, kick, snare, hat].map(Instrument.wavetable)
    }

    private static func slapIntoMotion() -> Pattern {
        var pattern = Pattern(id: 0, name: "Slap Into Motion", rowCount: 64, channelCount: 4)
        let bassNotes = [
            Note(.c, octave: 2), Note(.g, octave: 2), Note(.aSharp, octave: 1), Note(.f, octave: 2),
            Note(.c, octave: 2), Note(.dSharp, octave: 2), Note(.f, octave: 2), Note(.g, octave: 2),
        ]
        for (step, row) in [0, 8, 16, 24, 32, 40, 48, 56].enumerated() {
            pattern.rows[row].cells[0] = cell(bassNotes[step], instrument: InstrumentIndex.bass, volume: step.isMultiple(of: 2) ? 43 : 37)
        }

        let pianoNotes = [Note(.c, octave: 4), Note(.g, octave: 4), Note(.aSharp, octave: 4), Note(.f, octave: 4)]
        for (step, row) in [0, 16, 32, 48].enumerated() {
            pattern.rows[row].cells[1] = cell(pianoNotes[step], instrument: InstrumentIndex.piano, volume: 28)
            pattern.rows[row + 6].cells[1].effect = .nativeNoteOff(releaseSeconds: 0.24)
        }

        let pluckNotes = [
            Note(.g, octave: 4), Note(.c, octave: 5), Note(.dSharp, octave: 5), Note(.d, octave: 5),
            Note(.c, octave: 5), Note(.aSharp, octave: 4), Note(.g, octave: 4), Note(.f, octave: 4),
        ]
        for (step, row) in stride(from: 4, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[2] = cell(pluckNotes[step], instrument: InstrumentIndex.pluck, volume: 29)
        }
        addDrums(to: &pattern, variation: 0)
        return pattern
    }

    private static func koraGlass() -> Pattern {
        var pattern = Pattern(id: 1, name: "Kora Glass", rowCount: 64, channelCount: 4)
        let bassNotes = [Note(.d, octave: 2), Note(.a, octave: 1), Note(.c, octave: 2), Note(.g, octave: 1)]
        for (step, row) in [0, 16, 32, 48].enumerated() {
            pattern.rows[row].cells[0] = cell(bassNotes[step], instrument: InstrumentIndex.bass, volume: 40)
        }

        let koraNotes = [
            Note(.d, octave: 4), Note(.f, octave: 4), Note(.a, octave: 4), Note(.c, octave: 5),
            Note(.a, octave: 4), Note(.g, octave: 4), Note(.f, octave: 4), Note(.c, octave: 4),
            Note(.d, octave: 4), Note(.a, octave: 4), Note(.c, octave: 5), Note(.d, octave: 5),
            Note(.c, octave: 5), Note(.a, octave: 4), Note(.f, octave: 4), Note(.e, octave: 4),
        ]
        for (step, row) in stride(from: 0, to: 64, by: 4).enumerated() {
            pattern.rows[row].cells[1] = cell(koraNotes[step], instrument: InstrumentIndex.pluck, volume: step.isMultiple(of: 4) ? 31 : 25)
        }

        for (step, row) in [6, 14, 22, 30, 38, 46, 54, 62].enumerated() {
            let note = step.isMultiple(of: 2) ? Note(.g, octave: 5) : Note(.d, octave: 5)
            pattern.rows[row].cells[2] = cell(note, instrument: InstrumentIndex.bell, volume: 23)
        }
        addDrums(to: &pattern, variation: 1)
        return pattern
    }

    private static func tinesHorizon() -> Pattern {
        var pattern = Pattern(id: 2, name: "Tines Horizon", rowCount: 64, channelCount: 4)
        let roots = [Note(.f, octave: 2), Note(.c, octave: 2), Note(.dSharp, octave: 2), Note(.aSharp, octave: 1)]
        let tinesNotes = [Note(.f, octave: 4), Note(.c, octave: 4), Note(.dSharp, octave: 4), Note(.aSharp, octave: 3)]
        for (step, row) in [0, 16, 32, 48].enumerated() {
            pattern.rows[row].cells[0] = cell(roots[step], instrument: InstrumentIndex.bass, volume: 38)
            pattern.rows[row].cells[1] = cell(tinesNotes[step], instrument: InstrumentIndex.tines, volume: 27)
            pattern.rows[row + 14].cells[1].effect = .nativeNoteOff(releaseSeconds: 0.35)
        }

        let pianoLine = [
            Note(.c, octave: 5), Note(.a, octave: 4), Note(.g, octave: 4), Note(.f, octave: 4),
            Note(.g, octave: 4), Note(.aSharp, octave: 4), Note(.c, octave: 5), Note(.dSharp, octave: 5),
        ]
        for (step, row) in stride(from: 4, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[2] = cell(pianoLine[step], instrument: InstrumentIndex.piano, volume: 25)
        }
        addDrums(to: &pattern, variation: 2)
        return pattern
    }

    private static func hybridRelay() -> Pattern {
        var pattern = Pattern(id: 3, name: "Hybrid Relay", rowCount: 64, channelCount: 4)
        let bassNotes = [
            Note(.c, octave: 2), Note(.c, octave: 2), Note(.aSharp, octave: 1), Note(.g, octave: 1),
            Note(.f, octave: 2), Note(.dSharp, octave: 2), Note(.f, octave: 2), Note(.g, octave: 2),
        ]
        for (step, row) in stride(from: 0, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[0] = cell(bassNotes[step], instrument: InstrumentIndex.bass, volume: 42)
        }

        let relay: [(row: Int, note: Note, instrument: Int)] = [
            (0, Note(.c, octave: 4), InstrumentIndex.piano),
            (8, Note(.g, octave: 4), InstrumentIndex.pluck),
            (16, Note(.aSharp, octave: 4), InstrumentIndex.tines),
            (24, Note(.d, octave: 5), InstrumentIndex.bell),
            (32, Note(.f, octave: 4), InstrumentIndex.piano),
            (40, Note(.c, octave: 5), InstrumentIndex.pluck),
            (48, Note(.dSharp, octave: 5), InstrumentIndex.tines),
            (56, Note(.g, octave: 5), InstrumentIndex.bell),
        ]
        for event in relay {
            pattern.rows[event.row].cells[1] = cell(event.note, instrument: event.instrument, volume: 29)
        }

        for (step, row) in stride(from: 4, to: 64, by: 8).enumerated() {
            let note = step.isMultiple(of: 2) ? Note(.dSharp, octave: 5) : Note(.g, octave: 4)
            pattern.rows[row].cells[2] = cell(note, instrument: InstrumentIndex.pluck, volume: 26)
        }
        addDrums(to: &pattern, variation: 3)
        return pattern
    }

    private static func addDrums(to pattern: inout Pattern, variation: Int) {
        for bar in stride(from: 0, to: 64, by: 16) {
            let kickOffsets = switch variation {
                case 1: [0, 5, 10, 14]
                case 2: [0, 7, 10]
                case 3: [0, 3, 8, 11, 14]
                default: [0, 6, 10]
            }
            for offset in kickOffsets {
                pattern.rows[bar + offset].cells[3] = cell(Note(.c, octave: 3), instrument: InstrumentIndex.kick, volume: offset == 0 ? 50 : 42)
            }
            for offset in [4, 12] {
                pattern.rows[bar + offset].cells[3] = cell(Note(.c, octave: 4), instrument: InstrumentIndex.snare, volume: 42)
            }
            for offset in stride(from: 2, to: 16, by: 4) where pattern.rows[bar + offset].cells[3].isEmpty {
                pattern.rows[bar + offset].cells[3] = cell(Note(.c, octave: 6), instrument: InstrumentIndex.hat, volume: 22)
            }
        }
    }

    private static func cell(_ note: Note, instrument: Int, volume: UInt8) -> PatternCell {
        PatternCell(note: note, instrument: instrument, volume: volume)
    }
}
