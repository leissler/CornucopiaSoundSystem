import Foundation

/// A second deterministic, OCS-safe synth showcase built around dense percussion
/// and a continuously running ProTracker 0xy arpeggio channel.
public enum PercussiveChipDemoSong {
    private enum InstrumentIndex {
        static let pulseBass = 0
        static let arcadeArp = 1
        static let pwmBass = 2
        static let vibratoArp = 3
        static let tremoloBass = 4
        static let frameArp = 5
        static let kick = 6
        static let snare = 7
        static let hat = 8
        static let tick = 9
        static let lowTom = 10
        static let highTom = 11
        static let clap = 12
    }

    public static func make() -> PaulincheSong {
        let instruments = melodicInstruments() + percussionInstruments()
        let patterns = [
            arcadePulse(),
            pwmBreakbeat(),
            tremoloMachine(),
            finalBoss(),
        ]
        return PaulincheSong(
            title: "Percussive Chip Showcase",
            channelCount: 4,
            tempo: 138,
            speed: 6,
            groove: [6, 5, 6, 7],
            orders: patterns.map { OrderEntry(patternID: $0.id) },
            patterns: patterns,
            instruments: instruments
        )
    }

    private static func melodicInstruments() -> [Instrument] {
        [
            .wavetable(WavetableSynthPreset.narrowPulse.instrument(name: "Pocket Pulse Bass")),
            .wavetable(WavetableSynthPreset.initPulse.instrument(name: "Arcade Major Arp")),
            .wavetable(WavetableSynthPreset.squarePWM.instrument(name: "Square Motion Bass")),
            .wavetable(WavetableSynthPreset.vibratoLead.instrument(name: "Glass Vibrato Arp")),
            .wavetable(WavetableSynthPreset.tremoloPulse.instrument(name: "Tremolo Engine Bass")),
            .wavetable(WavetableSynthPreset.frameSweep.instrument(name: "Frame Runner Arp")),
        ]
    }

    private static func percussionInstruments() -> [Instrument] {
        var lowTom = WavetableSynthPreset.chipKick.instrument(name: "Low Electro Tom")
        lowTom.outputLevel = 0.78
        lowTom.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.18,
            sustain: 0
        )
        lowTom.synthProgram.pitchEnvelope = WavetablePitchEnvelope(
            isEnabled: true,
            startSemitones: 9,
            endSemitones: -3,
            duration: 0.13
        )

        var highTom = WavetableSynthPreset.chipKick.instrument(name: "High Electro Tom")
        highTom.outputLevel = 0.68
        highTom.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.12,
            sustain: 0
        )
        highTom.synthProgram.pitchEnvelope = WavetablePitchEnvelope(
            isEnabled: true,
            startSemitones: 14,
            endSemitones: 1,
            duration: 0.09
        )

        var clap = WavetableSynthPreset.noiseSnare.instrument(name: "Wide Noise Clap")
        clap.outputLevel = 0.48
        clap.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0.28,
            sustain: 0
        )
        clap.synthProgram.pitchEnvelope = WavetablePitchEnvelope()

        return [
            .wavetable(WavetableSynthPreset.chipKick.instrument(name: "Punch Chip Kick")),
            .wavetable(WavetableSynthPreset.noiseSnare.instrument(name: "Circuit Snare")),
            .wavetable(WavetableSynthPreset.closedHat.instrument(name: "Bit Hat")),
            .wavetable(WavetableSynthPreset.noiseTick.instrument(name: "Clock Tick")),
            .wavetable(lowTom),
            .wavetable(highTom),
            .wavetable(clap),
        ]
    }

    private static func arcadePulse() -> Pattern {
        makePattern(
            id: 0,
            name: "Arcade Pulse",
            bassInstrument: InstrumentIndex.pulseBass,
            bassNotes: [
                Note(.c, octave: 2), Note(.c, octave: 2), Note(.g, octave: 1), Note(.aSharp, octave: 1),
                Note(.a, octave: 1), Note(.a, octave: 1), Note(.f, octave: 1), Note(.g, octave: 1),
            ],
            bassRows: [0, 8, 16, 24, 32, 40, 48, 56],
            arpeggioInstrument: InstrumentIndex.arcadeArp,
            arpeggioRoots: [Note(.c, octave: 4), Note(.aSharp, octave: 3), Note(.a, octave: 3), Note(.g, octave: 3)],
            arpeggioArguments: [0x47, 0x37, 0x37, 0x47],
            percussionVariation: 0
        )
    }

    private static func pwmBreakbeat() -> Pattern {
        makePattern(
            id: 1,
            name: "PWM Breakbeat",
            bassInstrument: InstrumentIndex.pwmBass,
            bassNotes: [
                Note(.d, octave: 2), Note(.a, octave: 1), Note(.c, octave: 2), Note(.d, octave: 2),
                Note(.f, octave: 2), Note(.c, octave: 2), Note(.aSharp, octave: 1), Note(.c, octave: 2),
            ],
            bassRows: [0, 7, 14, 22, 32, 39, 46, 54],
            arpeggioInstrument: InstrumentIndex.vibratoArp,
            arpeggioRoots: [Note(.d, octave: 4), Note(.c, octave: 4), Note(.aSharp, octave: 3), Note(.c, octave: 4)],
            arpeggioArguments: [0x37, 0x47, 0x47, 0x47],
            percussionVariation: 1
        )
    }

    private static func tremoloMachine() -> Pattern {
        makePattern(
            id: 2,
            name: "Tremolo Machine",
            bassInstrument: InstrumentIndex.tremoloBass,
            bassNotes: [
                Note(.f, octave: 2), Note(.c, octave: 2), Note(.dSharp, octave: 2), Note(.c, octave: 2),
                Note(.gSharp, octave: 1), Note(.dSharp, octave: 2), Note(.aSharp, octave: 1), Note(.c, octave: 2),
            ],
            bassRows: [0, 10, 16, 26, 32, 42, 48, 58],
            arpeggioInstrument: InstrumentIndex.frameArp,
            arpeggioRoots: [Note(.f, octave: 3), Note(.dSharp, octave: 3), Note(.gSharp, octave: 3), Note(.aSharp, octave: 3)],
            arpeggioArguments: [0x37, 0x47, 0x47, 0x47],
            percussionVariation: 2
        )
    }

    private static func finalBoss() -> Pattern {
        makePattern(
            id: 3,
            name: "Final Boss",
            bassInstrument: InstrumentIndex.pulseBass,
            bassNotes: [
                Note(.e, octave: 2), Note(.b, octave: 1), Note(.d, octave: 2), Note(.e, octave: 2),
                Note(.c, octave: 2), Note(.g, octave: 1), Note(.d, octave: 2), Note(.b, octave: 1),
            ],
            bassRows: [0, 6, 14, 24, 32, 38, 46, 56],
            arpeggioInstrument: InstrumentIndex.vibratoArp,
            arpeggioRoots: [Note(.e, octave: 4), Note(.d, octave: 4), Note(.c, octave: 4), Note(.b, octave: 3)],
            arpeggioArguments: [0x37, 0x37, 0x47, 0x37],
            percussionVariation: 3
        )
    }

    private static func makePattern(
        id: Int,
        name: String,
        bassInstrument: Int,
        bassNotes: [Note],
        bassRows: [Int],
        arpeggioInstrument: Int,
        arpeggioRoots: [Note],
        arpeggioArguments: [UInt8],
        percussionVariation: Int
    ) -> Pattern {
        var pattern = Pattern(id: id, name: name, rowCount: 64, channelCount: 4)
        for (step, row) in bassRows.enumerated() where pattern.rows.indices.contains(row) {
            pattern.rows[row].cells[0] = cell(
                bassNotes[step % bassNotes.count],
                instrument: bassInstrument,
                volume: step.isMultiple(of: 2) ? 40 : 35
            )
        }
        addArpeggioTrack(
            to: &pattern,
            instrument: arpeggioInstrument,
            roots: arpeggioRoots,
            arguments: arpeggioArguments
        )
        addPercussion(to: &pattern, variation: percussionVariation)
        return pattern
    }

    /// Reasserting 0xy on every row keeps the arpeggio running continuously;
    /// note events at each 16-row phrase choose the chord root.
    private static func addArpeggioTrack(
        to pattern: inout Pattern,
        instrument: Int,
        roots: [Note],
        arguments: [UInt8]
    ) {
        for row in pattern.rows.indices {
            let phrase = row / 16
            let effect = EffectCommand(code: "0", argument: arguments[phrase % arguments.count])
            if row.isMultiple(of: 16) {
                pattern.rows[row].cells[1] = PatternCell(
                    note: roots[phrase % roots.count],
                    instrument: instrument,
                    volume: 27,
                    effect: effect
                )
            } else {
                pattern.rows[row].cells[1] = PatternCell(effect: effect)
            }
        }
    }

    private static func addPercussion(to pattern: inout Pattern, variation: Int) {
        let bodyHits: [(offset: Int, instrument: Int, note: Note, volume: UInt8)] = switch variation {
            case 1: [
                (0, InstrumentIndex.kick, Note(.c, octave: 3), 52),
                (3, InstrumentIndex.kick, Note(.c, octave: 3), 40),
                (4, InstrumentIndex.snare, Note(.c, octave: 4), 43),
                (7, InstrumentIndex.kick, Note(.c, octave: 3), 46),
                (10, InstrumentIndex.kick, Note(.c, octave: 3), 50),
                (12, InstrumentIndex.clap, Note(.c, octave: 4), 39),
                (13, InstrumentIndex.highTom, Note(.g, octave: 3), 34),
                (14, InstrumentIndex.lowTom, Note(.c, octave: 3), 38),
            ]
            case 2: [
                (0, InstrumentIndex.kick, Note(.c, octave: 3), 52),
                (4, InstrumentIndex.snare, Note(.c, octave: 4), 42),
                (5, InstrumentIndex.kick, Note(.c, octave: 3), 40),
                (8, InstrumentIndex.kick, Note(.c, octave: 3), 48),
                (11, InstrumentIndex.kick, Note(.c, octave: 3), 42),
                (12, InstrumentIndex.clap, Note(.c, octave: 4), 38),
                (13, InstrumentIndex.lowTom, Note(.c, octave: 3), 36),
                (14, InstrumentIndex.highTom, Note(.f, octave: 3), 34),
                (15, InstrumentIndex.highTom, Note(.a, octave: 3), 30),
            ]
            case 3: [
                (0, InstrumentIndex.kick, Note(.c, octave: 3), 54),
                (2, InstrumentIndex.kick, Note(.c, octave: 3), 38),
                (4, InstrumentIndex.snare, Note(.c, octave: 4), 44),
                (7, InstrumentIndex.kick, Note(.c, octave: 3), 46),
                (10, InstrumentIndex.kick, Note(.c, octave: 3), 51),
                (12, InstrumentIndex.clap, Note(.c, octave: 4), 41),
                (14, InstrumentIndex.lowTom, Note(.c, octave: 3), 39),
                (15, InstrumentIndex.highTom, Note(.g, octave: 3), 35),
            ]
            default: [
                (0, InstrumentIndex.kick, Note(.c, octave: 3), 52),
                (4, InstrumentIndex.snare, Note(.c, octave: 4), 42),
                (6, InstrumentIndex.kick, Note(.c, octave: 3), 41),
                (10, InstrumentIndex.kick, Note(.c, octave: 3), 49),
                (12, InstrumentIndex.snare, Note(.c, octave: 4), 43),
                (14, InstrumentIndex.lowTom, Note(.c, octave: 3), 37),
                (15, InstrumentIndex.highTom, Note(.g, octave: 3), 33),
            ]
        }

        for barStart in stride(from: 0, to: 64, by: 16) {
            for hit in bodyHits {
                let row = barStart + hit.offset
                pattern.rows[row].cells[2] = cell(hit.note, instrument: hit.instrument, volume: hit.volume)
            }
            for offset in stride(from: 0, to: 16, by: 2) {
                let row = barStart + offset
                pattern.rows[row].cells[3] = cell(
                    Note(.c, octave: 6),
                    instrument: InstrumentIndex.hat,
                    volume: offset.isMultiple(of: 4) ? 25 : 19
                )
            }
            for offset in [3, 7, 11, 15] {
                pattern.rows[barStart + offset].cells[3] = cell(
                    Note(.c, octave: 6),
                    instrument: InstrumentIndex.tick,
                    volume: 17
                )
            }
        }
    }

    private static func cell(_ note: Note, instrument: Int, volume: UInt8) -> PatternCell {
        PatternCell(note: note, instrument: instrument, volume: volume)
    }
}
