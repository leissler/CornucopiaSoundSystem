import Foundation

/// A musical, OCS-safe showcase for the live wavetable macro engine.
/// Every sound is generated from a synth preset; no host-baked samples are
/// required by the Amiga player.
public enum WavetableDemoSong {
    public static func make() -> PaulincheSong {
        let presets: [(WavetableSynthPreset, String)] = [
            (.slowPWM, "Velvet PWM Bass"),
            (.scanVibrato, "Scanning Lead"),
            (.resonantSweep, "Resonant Chord"),
            (.acidSquelch, "Acid Sequence"),
            (.ringBell, "Ring Bell"),
            (.metalDrone, "Metal Drone"),
            (.chipKick, "Chip Kick"),
            (.noiseSnare, "Noise Snare"),
            (.closedHat, "Closed Hat"),
            (.noiseTick, "Noise Tick"),
        ]
        var instruments = presets.map { preset, name in
            Instrument.wavetable(preset.instrument(name: name))
        }
        instruments.append(contentsOf: beatSyncedInstruments())

        let patterns = [pwmGroove(), resonantSequence(), metalFinale(), beatSyncSuite()]
        return PaulincheSong(
            title: "Synth Engine Showcase",
            channelCount: 4,
            tempo: 125,
            speed: 6,
            groove: [6, 7],
            orders: patterns.map { OrderEntry(patternID: $0.id) },
            patterns: patterns,
            instruments: instruments
        )
    }

    private static func pwmGroove() -> Pattern {
        var pattern = Pattern(id: 0, name: "Velvet PWM", rowCount: 64, channelCount: 4)
        let bass = [Note(.c, octave: 2), Note(.g, octave: 2), Note(.f, octave: 2), Note(.g, octave: 2)]
        for (step, row) in stride(from: 0, to: 64, by: 16).enumerated() {
            pattern.rows[row].cells[0] = cell(bass[step], instrument: 0, volume: 42)
        }

        let lead = [
            Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4), Note(.b, octave: 4),
            Note(.a, octave: 4), Note(.g, octave: 4), Note(.e, octave: 4), Note(.d, octave: 4),
        ]
        for (step, row) in stride(from: 0, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[1] = cell(lead[step], instrument: 1, volume: 30)
        }

        addBackbeat(to: &pattern)
        addHats(to: &pattern, every: 4)
        return pattern
    }

    private static func resonantSequence() -> Pattern {
        var pattern = Pattern(id: 1, name: "Resonant Flight", rowCount: 64, channelCount: 4)
        let acid = [
            Note(.c, octave: 3), Note(.c, octave: 3), Note(.e, octave: 3), Note(.g, octave: 3),
            Note(.a, octave: 2), Note(.a, octave: 2), Note(.g, octave: 2), Note(.b, octave: 2),
        ]
        for (step, row) in stride(from: 0, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[0] = cell(acid[step], instrument: 3, volume: 40)
        }

        let chords = [Note(.c, octave: 4), Note(.a, octave: 3), Note(.f, octave: 3), Note(.g, octave: 3)]
        for (step, row) in stride(from: 0, to: 64, by: 16).enumerated() {
            pattern.rows[row].cells[1] = cell(chords[step], instrument: 2, volume: 32)
        }
        for row in [12, 28, 44, 60] {
            pattern.rows[row].cells[2] = cell(Note(.c, octave: 5), instrument: 4, volume: 28)
        }
        addHats(to: &pattern, every: 4)
        for row in [0, 16, 32, 48] {
            pattern.rows[row].cells[2] = cell(Note(.c, octave: 3), instrument: 6, volume: 48)
        }
        return pattern
    }

    private static func metalFinale() -> Pattern {
        var pattern = Pattern(id: 2, name: "Metal Finale", rowCount: 64, channelCount: 4)
        pattern.rows[0].cells[0] = cell(Note(.c, octave: 3), instrument: 5, volume: 30)
        pattern.rows[32].cells[0] = cell(Note(.g, octave: 2), instrument: 5, volume: 30)

        let bass = [Note(.c, octave: 2), Note(.e, octave: 2), Note(.f, octave: 2), Note(.g, octave: 2)]
        for (step, row) in stride(from: 0, to: 64, by: 16).enumerated() {
            pattern.rows[row].cells[1] = cell(bass[step], instrument: 0, volume: 38)
        }

        addBackbeat(to: &pattern)
        for (step, row) in stride(from: 2, to: 64, by: 4).enumerated() {
            let instrument = step.isMultiple(of: 2) ? 8 : 9
            pattern.rows[row].cells[3] = cell(Note(.c, octave: 6), instrument: instrument, volume: 24)
        }
        return pattern
    }

    /// Slots 10-12: the tempo-synced counterparts — periods are beat values,
    /// so they ride the groove instead of a fixed Hz rate.
    private static func beatSyncedInstruments() -> [Instrument] {
        var syncedBass = WavetableSynthPreset.slowPWM.instrument(name: "Synced PWM Bass")
        syncedBass.synthProgram.pwm.beatSyncPeriod = 2

        var tripletLead = WavetableSynthPreset.vibratoLead.instrument(name: "Triplet Vibrato Lead")
        tripletLead.synthProgram.vibrato.beatSyncPeriod = 1.0 / 3.0

        var barSweepPad = WavetableSynthPreset.frameSweep.instrument(name: "Bar Sweep Pad")
        barSweepPad.synthProgram.frameScan.beatSyncPeriod = 4
        barSweepPad.synthProgram.tremolo.isEnabled = true
        barSweepPad.synthProgram.tremolo.depth = 0.25
        barSweepPad.synthProgram.tremolo.beatSyncPeriod = 1

        return [.wavetable(syncedBass), .wavetable(tripletLead), .wavetable(barSweepPad)]
    }

    /// Every period here is a beat multiple: the two-beat PWM breathes twice
    /// per bar, the pad sweeps exactly one bar, its tremolo pulses on the
    /// beat, and the lead vibrato is a triplet — audible against kick + hats.
    private static func beatSyncSuite() -> Pattern {
        var pattern = Pattern(id: 3, name: "Beat-Sync Suite", rowCount: 64, channelCount: 4)
        let bass = [Note(.c, octave: 2), Note(.c, octave: 2), Note(.f, octave: 2), Note(.g, octave: 2)]
        for (step, row) in stride(from: 0, to: 64, by: 16).enumerated() {
            pattern.rows[row].cells[0] = cell(bass[step], instrument: 10, volume: 44)
        }

        pattern.rows[0].cells[1] = cell(Note(.c, octave: 4), instrument: 12, volume: 30)
        pattern.rows[32].cells[1] = cell(Note(.a, octave: 3), instrument: 12, volume: 30)

        let lead = [
            Note(.e, octave: 4), Note(.g, octave: 4), Note(.a, octave: 4), Note(.g, octave: 4),
            Note(.c, octave: 5), Note(.b, octave: 4), Note(.g, octave: 4), Note(.e, octave: 4),
        ]
        for (step, row) in stride(from: 4, to: 64, by: 8).enumerated() {
            pattern.rows[row].cells[2] = cell(lead[step], instrument: 11, volume: 30)
        }

        for row in stride(from: 0, to: 64, by: 16) {
            pattern.rows[row].cells[3] = cell(Note(.c, octave: 3), instrument: 6, volume: 50)
        }
        for row in stride(from: 8, to: 64, by: 16) {
            pattern.rows[row].cells[3] = cell(Note(.c, octave: 6), instrument: 8, volume: 24)
        }
        return pattern
    }

    private static func addBackbeat(to pattern: inout Pattern) {
        for row in stride(from: 0, to: 64, by: 16) {
            pattern.rows[row].cells[2] = cell(Note(.c, octave: 3), instrument: 6, volume: 50)
            pattern.rows[row + 8].cells[2] = cell(Note(.c, octave: 4), instrument: 7, volume: 42)
        }
    }

    private static func addHats(to pattern: inout Pattern, every step: Int) {
        for row in stride(from: 2, to: 64, by: step) {
            pattern.rows[row].cells[3] = cell(Note(.c, octave: 6), instrument: 8, volume: 24)
        }
    }

    private static func cell(_ note: Note, instrument: Int, volume: UInt8) -> PatternCell {
        PatternCell(note: note, instrument: instrument, volume: volume)
    }
}
