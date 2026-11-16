import Foundation

public struct OCSPlayerSmokeFixture: Equatable, Sendable {
    public var id: String
    public var title: String
    public var purpose: String
    public var song: PaulincheSong

    public init(id: String, title: String, purpose: String, song: PaulincheSong) {
        self.id = id
        self.title = title
        self.purpose = purpose
        self.song = song
    }
}

public enum OCSPlayerSmokeFixtures {
    public static func all() -> [OCSPlayerSmokeFixture] {
        [
            monoPulse(),
            loopSustain(),
            twoVoiceEffects(),
            drumOneShots(),
            staticWavetable(),
            denseFourTrigger(),
            bassLeadDrums(),
            wavetableArpDrums(),
            fourChannelGroove(),
            wavetableMacroQuartet(),
            grooveSwing(),
            vibratoTremolo(),
            songFlowJumps(),
            fastRhythmicGate(),
            nativeNoteOff(),
        ]
    }

    public static func sketchStarterSong() -> PaulincheSong {
        let bass = Instrument.sample(sample(
            name: "OCS Bass",
            frames: softSquareFrames(count: 160, amplitude: 0.7),
            sampleRate: 8_000,
            defaultVolume: 44,
            rootNote: Note(.c, octave: 3),
            loop: SampleLoop(startFrame: 0, endFrame: 160)
        ))
        let lead = Instrument.sample(sample(
            name: "OCS Lead",
            frames: sawFrames(count: 128, amplitude: 0.58),
            sampleRate: 10_000,
            defaultVolume: 34,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let kick = Instrument.sample(sample(
            name: "OCS Kick",
            frames: decayingSineFrames(count: 300, cycles: 4, amplitude: 0.95),
            sampleRate: 11_025,
            defaultVolume: 56,
            rootNote: Note(.c, octave: 3)
        ))
        let snare = Instrument.sample(sample(
            name: "OCS Snare",
            frames: noiseFrames(count: 220, amplitude: 0.62, seed: 0x5053),
            sampleRate: 11_025,
            defaultVolume: 40,
            rootNote: Note(.c, octave: 4)
        ))
        let hat = Instrument.sample(sample(
            name: "OCS Hat",
            frames: noiseFrames(count: 84, amplitude: 0.32, seed: 0x5011),
            sampleRate: 14_000,
            defaultVolume: 26,
            rootNote: Note(.c, octave: 5)
        ))
        let pulse = Instrument.wavetable(WavetableInstrument(
            name: "OCS Pulse WT",
            waveform: .pulse,
            frameCount: 1,
            frameSize: 64,
            outputLevel: 0.5,
            duty: 0.24
        ))
        let pattern = Pattern(id: 0, name: "OCS Sketch", rowCount: 64, channelCount: 4)
        return PaulincheSong(
            title: "OCS Sketch",
            channelCount: 4,
            tempo: 125,
            speed: 6,
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: [bass, lead, kick, snare, hat, pulse]
        )
    }

    private static func monoPulse() -> OCSPlayerSmokeFixture {
        let lead = Instrument.sample(sample(
            name: "Mono Square",
            frames: squareFrames(count: 96),
            sampleRate: 8_000,
            defaultVolume: 44,
            loop: SampleLoop(startFrame: 0, endFrame: 96)
        ))
        var pattern = Pattern(id: 0, name: "Sparse melody", rowCount: 64, channelCount: 4)
        let notes = [Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4), Note(.b, octave: 3)]
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[0] = PatternCell(note: notes[(row / 8) % notes.count], instrument: 0, volume: 44)
        }
        return fixture(
            id: "01-mono-pulse",
            title: "OCS Smoke 01 Mono Pulse",
            purpose: "Single-channel sample retriggers with a looped waveform.",
            instruments: [lead],
            pattern: pattern
        )
    }

    private static func loopSustain() -> OCSPlayerSmokeFixture {
        let bass = Instrument.sample(sample(
            name: "Loop Bass",
            frames: sineFrames(count: 160, cycles: 2, amplitude: 0.8),
            sampleRate: 11_025,
            defaultVolume: 48,
            loop: SampleLoop(startFrame: 32, endFrame: 160)
        ))
        var pattern = Pattern(id: 0, name: "Loop sustain", rowCount: 64, channelCount: 4)
        pattern.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 48)
        pattern.rows[16].cells[0] = PatternCell(note: Note(.f, octave: 3), instrument: 0)
        pattern.rows[32].cells[0] = PatternCell(note: Note(.g, octave: 3), instrument: 0)
        pattern.rows[48].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        return fixture(
            id: "02-loop-sustain",
            title: "OCS Smoke 02 Loop Sustain",
            purpose: "Loop pointer refresh after one-shot start, without dense rows.",
            instruments: [bass],
            pattern: pattern
        )
    }

    private static func twoVoiceEffects() -> OCSPlayerSmokeFixture {
        let lead = Instrument.sample(sample(
            name: "Slide Lead",
            frames: sawFrames(count: 128, amplitude: 0.75),
            sampleRate: 10_000,
            defaultVolume: 42,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let pad = Instrument.sample(sample(
            name: "Soft Pad",
            frames: sineFrames(count: 192, cycles: 1, amplitude: 0.55),
            sampleRate: 8_000,
            defaultVolume: 34,
            loop: SampleLoop(startFrame: 0, endFrame: 192)
        ))
        var pattern = Pattern(id: 0, name: "Effects", rowCount: 64, channelCount: 4)
        pattern.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 42, effect: EffectCommand(code: "F", argument: 6))
        pattern.rows[0].cells[1] = PatternCell(note: Note(.c, octave: 3), instrument: 1, volume: 34)
        pattern.rows[8].cells[0] = PatternCell(effect: EffectCommand(code: "1", argument: 2))
        pattern.rows[12].cells[0] = PatternCell(effect: EffectCommand(code: "2", argument: 2))
        let preciseGlideRate = Double(
            Int(Note(.c, octave: 4).amigaPeriod) - Int(Note(.g, octave: 4).amigaPeriod)
        ) / 80
        pattern.rows[16].cells[0] = PatternCell(
            note: Note(.g, octave: 4),
            effect: .preciseTonePortamento(rate: preciseGlideRate)
        )
        for row in 17..<32 {
            pattern.rows[row].cells[0].effect = .preciseTonePortamento(
                rate: preciseGlideRate,
                continuePreviousRate: true
            )
        }
        pattern.rows[24].cells[1] = PatternCell(effect: EffectCommand(code: "A", argument: 0x03))
        pattern.rows[32].cells[0] = PatternCell(note: Note(.e, octave: 4), instrument: 0, effect: EffectCommand(code: "0", argument: 0x37))
        pattern.rows[48].cells[0] = PatternCell(effect: EffectCommand(code: "C", argument: 24))
        return fixture(
            id: "03-two-voice-effects",
            title: "OCS Smoke 03 Two Voice Effects",
            purpose: "Supported tick effects on two channels: slides, precise glide, arpeggio, volume slide, set volume.",
            instruments: [lead, pad],
            pattern: pattern
        )
    }

    private static func drumOneShots() -> OCSPlayerSmokeFixture {
        let kick = Instrument.sample(sample(
            name: "Tiny Kick",
            frames: decayingSineFrames(count: 320, cycles: 5, amplitude: 0.95),
            sampleRate: 11_025,
            defaultVolume: 56
        ))
        let snare = Instrument.sample(sample(
            name: "Tiny Snare",
            frames: noiseFrames(count: 260, amplitude: 0.7, seed: 0x51A9),
            sampleRate: 11_025,
            defaultVolume: 42
        ))
        let hat = Instrument.sample(sample(
            name: "Tiny Hat",
            frames: noiseFrames(count: 96, amplitude: 0.35, seed: 0xC001),
            sampleRate: 14_000,
            defaultVolume: 28
        ))
        var pattern = Pattern(id: 0, name: "One-shots", rowCount: 64, channelCount: 4)
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        }
        for row in stride(from: 4, to: 64, by: 8) {
            pattern.rows[row].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 1)
        }
        for row in stride(from: 2, to: 64, by: 4) {
            pattern.rows[row].cells[2] = PatternCell(note: Note(.c, octave: 5), instrument: 2)
        }
        return fixture(
            id: "04-drum-one-shots",
            title: "OCS Smoke 04 Drum One-Shots",
            purpose: "Short non-looped samples and delayed silence-loop refresh.",
            instruments: [kick, snare, hat],
            pattern: pattern
        )
    }

    private static func staticWavetable() -> OCSPlayerSmokeFixture {
        let pulse = Instrument.wavetable(WavetableInstrument(
            name: "Static Pulse",
            waveform: .pulse,
            frameCount: 1,
            frameSize: 64,
            outputLevel: 0.55,
            duty: 0.25
        ))
        var pattern = Pattern(id: 0, name: "Static wavetable", rowCount: 64, channelCount: 4)
        let notes = [Note(.c, octave: 4), Note(.d, octave: 4), Note(.f, octave: 4), Note(.g, octave: 4)]
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[0] = PatternCell(note: notes[(row / 8) % notes.count], instrument: 0, volume: 36)
        }
        return fixture(
            id: "05-static-wavetable",
            title: "OCS Smoke 05 Static Wavetable",
            purpose: "Simple Paulinche wavetable material that should compile into OCS sample data.",
            instruments: [pulse],
            pattern: pattern
        )
    }

    /// Worst-case wave-macro load: four modulated chip wavetables retrigger on
    /// the same rows and run their tick macros on every channel every frame.
    private static func wavetableMacroQuartet() -> OCSPlayerSmokeFixture {
        var sweepWavetable = WavetableSynthPreset.resonantSweep.instrument(name: "Macro Sweep")
        sweepWavetable.synthProgram.frameScan = WavetableFrameScanModulation(
            isEnabled: true,
            shape: .triangle,
            rate: 0.625,
            depthFrames: 4,
            delayDuration: 0.1,
            fadeInDuration: 0.25
        )
        let sweep = Instrument.wavetable(sweepWavetable)
        var acidWavetable = WavetableSynthPreset.acidSquelch.instrument(name: "Macro Acid")
        acidWavetable.synthProgram.tremolo = WavetableTremoloModulation(
            isEnabled: true,
            shape: .sine,
            rate: 4,
            depth: 0.18,
            delayDuration: 0.12,
            fadeInDuration: 0.24
        )
        let acid = Instrument.wavetable(acidWavetable)
        let bell = Instrument.wavetable(WavetableSynthPreset.ringBell.instrument(name: "Macro Bell"))
        var pwm = WavetableSynthPreset.slowPWM.instrument(name: "Macro PWM")
        pwm.synthProgram.vibrato = WavetablePitchModulation(
            isEnabled: true,
            shape: .sine,
            rate: 5.5,
            depthSemitones: 0.3,
            delayDuration: 0.18,
            fadeInDuration: 0.4
        )
        let pwmLead = Instrument.wavetable(pwm)

        var pattern = Pattern(id: 0, name: "Wave macro quartet", rowCount: 64, channelCount: 4)
        let roots = [Note(.c, octave: 3), Note(.g, octave: 3), Note(.c, octave: 4), Note(.e, octave: 4)]
        for row in stride(from: 0, to: 64, by: 8) {
            let root = roots[(row / 8) % roots.count]
            pattern.rows[row].cells = [
                PatternCell(note: root, instrument: 0, volume: 40),
                PatternCell(note: Note(midiNote: root.midiNote + 7) ?? root, instrument: 1, volume: 36),
                PatternCell(note: Note(midiNote: root.midiNote + 12) ?? root, instrument: 2, volume: 34),
                PatternCell(note: Note(midiNote: root.midiNote + 16) ?? root, instrument: 3, volume: 30),
            ]
        }
        return fixture(
            id: "10-wavetable-macro-quartet",
            title: "OCS Smoke 10 Wavetable Macro Quartet",
            purpose: "Raster budget sentinel for four simultaneous wave-macro channels with delayed/fading frame scan, tremolo, PWM, and vibrato.",
            instruments: [sweep, acid, bell, pwmLead],
            pattern: pattern
        )
    }

    private static func denseFourTrigger() -> OCSPlayerSmokeFixture {
        let click = Instrument.sample(sample(
            name: "Dense Click",
            frames: decayingSineFrames(count: 96, cycles: 2, amplitude: 0.75),
            sampleRate: 8_000,
            defaultVolume: 36
        ))
        var pattern = Pattern(id: 0, name: "Dense row", rowCount: 64, channelCount: 4)
        for row in stride(from: 0, to: 64, by: 16) {
            pattern.rows[row].cells = [
                PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 36),
                PatternCell(note: Note(.e, octave: 4), instrument: 0, volume: 36),
                PatternCell(note: Note(.g, octave: 4), instrument: 0, volume: 36),
                PatternCell(note: Note(.c, octave: 5), instrument: 0, volume: 36),
            ]
        }
        return fixture(
            id: "06-dense-four-trigger",
            title: "OCS Smoke 06 Dense Four Trigger",
            purpose: "Budget sentinel for four simultaneous note retriggers in Paulinche-authored material.",
            instruments: [click],
            pattern: pattern
        )
    }

    private static func bassLeadDrums() -> OCSPlayerSmokeFixture {
        let bass = Instrument.sample(sample(
            name: "Round Bass",
            frames: sineFrames(count: 192, cycles: 2, amplitude: 0.82),
            sampleRate: 9_000,
            defaultVolume: 46,
            rootNote: Note(.c, octave: 3),
            loop: SampleLoop(startFrame: 32, endFrame: 192)
        ))
        let lead = Instrument.sample(sample(
            name: "Bright Lead",
            frames: sawFrames(count: 128, amplitude: 0.62),
            sampleRate: 10_000,
            defaultVolume: 34,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let kick = Instrument.sample(sample(
            name: "Groove Kick",
            frames: decayingSineFrames(count: 300, cycles: 4, amplitude: 0.95),
            sampleRate: 11_025,
            defaultVolume: 56,
            rootNote: Note(.c, octave: 3)
        ))
        let snare = Instrument.sample(sample(
            name: "Groove Snare",
            frames: noiseFrames(count: 220, amplitude: 0.62, seed: 0x534E),
            sampleRate: 11_025,
            defaultVolume: 40,
            rootNote: Note(.c, octave: 4)
        ))
        var pattern = Pattern(id: 0, name: "Bass lead drums", rowCount: 64, channelCount: 4)
        let bassNotes = [Note(.c, octave: 3), Note(.c, octave: 3), Note(.f, octave: 3), Note(.g, octave: 3)]
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[0] = PatternCell(note: bassNotes[(row / 8) % bassNotes.count], instrument: 0, volume: 46)
        }
        let leadRows: [(Int, Note, UInt8)] = [
            (4, Note(.g, octave: 4), 32),
            (12, Note(.a, octave: 4), 34),
            (20, Note(.c, octave: 5), 36),
            (28, Note(.d, octave: 5), 34),
            (36, Note(.c, octave: 5), 34),
            (44, Note(.a, octave: 4), 32),
            (52, Note(.g, octave: 4), 34),
            (60, Note(.e, octave: 4), 30),
        ]
        for (row, note, volume) in leadRows {
            pattern.rows[row].cells[1] = PatternCell(note: note, instrument: 1, volume: volume)
        }
        for row in stride(from: 0, to: 64, by: 16) {
            pattern.rows[row].cells[2] = PatternCell(note: Note(.c, octave: 3), instrument: 2)
            pattern.rows[row + 8].cells[2] = PatternCell(note: Note(.c, octave: 3), instrument: 2, volume: 44)
        }
        for row in [8, 24, 40, 56] {
            pattern.rows[row].cells[3] = PatternCell(note: Note(.c, octave: 4), instrument: 3)
        }
        return fixture(
            id: "07-bass-lead-drums",
            title: "OCS Music 07 Bass Lead Drums",
            purpose: "Musical four-channel loop with bass, lead, kick, and snare.",
            instruments: [bass, lead, kick, snare],
            pattern: pattern
        )
    }

    private static func wavetableArpDrums() -> OCSPlayerSmokeFixture {
        let arp = Instrument.wavetable(WavetableInstrument(
            name: "Pulse Arp",
            waveform: .pulse,
            frameCount: 1,
            frameSize: 64,
            outputLevel: 0.5,
            duty: 0.2
        ))
        let sub = Instrument.sample(sample(
            name: "Sub Anchor",
            frames: sineFrames(count: 160, cycles: 1, amplitude: 0.72),
            sampleRate: 8_000,
            defaultVolume: 42,
            rootNote: Note(.c, octave: 3),
            loop: SampleLoop(startFrame: 0, endFrame: 160)
        ))
        let kick = Instrument.sample(sample(
            name: "Arp Kick",
            frames: decayingSineFrames(count: 260, cycles: 3, amplitude: 0.9),
            sampleRate: 11_025,
            defaultVolume: 54,
            rootNote: Note(.c, octave: 3)
        ))
        let hat = Instrument.sample(sample(
            name: "Arp Hat",
            frames: noiseFrames(count: 84, amplitude: 0.32, seed: 0xA701),
            sampleRate: 14_000,
            defaultVolume: 26,
            rootNote: Note(.c, octave: 5)
        ))
        var pattern = Pattern(id: 0, name: "Wavetable arp drums", rowCount: 64, channelCount: 4)
        let arpNotes = [Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4), Note(.b, octave: 4)]
        for row in stride(from: 0, to: 64, by: 4) {
            pattern.rows[row].cells[0] = PatternCell(note: arpNotes[(row / 4) % arpNotes.count], instrument: 0, volume: 32)
        }
        for row in stride(from: 0, to: 64, by: 16) {
            pattern.rows[row].cells[1] = PatternCell(note: Note(.c, octave: 3), instrument: 1, volume: 42)
            pattern.rows[row + 8].cells[1] = PatternCell(note: Note(.g, octave: 2), instrument: 1, volume: 38)
        }
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[2] = PatternCell(note: Note(.c, octave: 3), instrument: 2)
        }
        for row in stride(from: 2, to: 64, by: 4) {
            pattern.rows[row].cells[3] = PatternCell(note: Note(.c, octave: 5), instrument: 3)
        }
        return fixture(
            id: "08-wavetable-arp-drums",
            title: "OCS Music 08 Wavetable Arp Drums",
            purpose: "Static wavetable arpeggio with bass anchor and sample drums.",
            instruments: [arp, sub, kick, hat],
            pattern: pattern
        )
    }

    private static func fourChannelGroove() -> OCSPlayerSmokeFixture {
        let bass = Instrument.sample(sample(
            name: "Slide Bass",
            frames: softSquareFrames(count: 160, amplitude: 0.72),
            sampleRate: 8_000,
            defaultVolume: 44,
            rootNote: Note(.c, octave: 3),
            loop: SampleLoop(startFrame: 0, endFrame: 160)
        ))
        let lead = Instrument.sample(sample(
            name: "Porta Lead",
            frames: sawFrames(count: 128, amplitude: 0.55),
            sampleRate: 10_000,
            defaultVolume: 34,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let snare = Instrument.sample(sample(
            name: "Short Snare",
            frames: noiseFrames(count: 180, amplitude: 0.58, seed: 0x5A11),
            sampleRate: 11_025,
            defaultVolume: 38,
            rootNote: Note(.c, octave: 4)
        ))
        let hat = Instrument.sample(sample(
            name: "Short Hat",
            frames: noiseFrames(count: 72, amplitude: 0.3, seed: 0xBEEF),
            sampleRate: 14_000,
            defaultVolume: 24,
            rootNote: Note(.c, octave: 5)
        ))
        var pattern = Pattern(id: 0, name: "Four channel groove", rowCount: 64, channelCount: 4)
        for row in stride(from: 0, to: 64, by: 8) {
            let note = row % 16 == 0 ? Note(.c, octave: 3) : Note(.g, octave: 2)
            pattern.rows[row].cells[0] = PatternCell(note: note, instrument: 0, volume: 44)
        }
        pattern.rows[12].cells[0] = PatternCell(effect: EffectCommand(code: "1", argument: 2))
        pattern.rows[28].cells[0] = PatternCell(effect: EffectCommand(code: "2", argument: 2))
        pattern.rows[44].cells[0] = PatternCell(effect: EffectCommand(code: "A", argument: 0x02))

        pattern.rows[4].cells[1] = PatternCell(note: Note(.e, octave: 4), instrument: 1, volume: 34)
        pattern.rows[16].cells[1] = PatternCell(note: Note(.g, octave: 4), effect: EffectCommand(code: "3", argument: 3))
        pattern.rows[32].cells[1] = PatternCell(note: Note(.b, octave: 4), effect: EffectCommand(code: "3", argument: 4))
        pattern.rows[48].cells[1] = PatternCell(note: Note(.g, octave: 4), instrument: 1, volume: 30, effect: EffectCommand(code: "0", argument: 0x37))

        for row in [8, 24, 40, 56] {
            pattern.rows[row].cells[2] = PatternCell(note: Note(.c, octave: 4), instrument: 2)
        }
        for row in stride(from: 2, to: 64, by: 4) {
            pattern.rows[row].cells[3] = PatternCell(note: Note(.c, octave: 5), instrument: 3)
        }
        return fixture(
            id: "09-four-channel-groove",
            title: "OCS Music 09 Four Channel Groove",
            purpose: "Musical dense loop with supported slides, portamento, arpeggio, and one-shot percussion.",
            instruments: [bass, lead, snare, hat],
            pattern: pattern
        )
    }

    /// Swing groove: rows alternate 7 and 5 ticks (long-short) instead of a
    /// flat speed 6. Row lengths must alternate in the trace while the average
    /// tempo stays put, proving intermediate/swing timing on the fixed 50 Hz
    /// VBlank tick.
    private static func grooveSwing() -> OCSPlayerSmokeFixture {
        let lead = Instrument.sample(sample(
            name: "Groove Square",
            frames: squareFrames(count: 96),
            sampleRate: 8_000,
            defaultVolume: 44,
            loop: SampleLoop(startFrame: 0, endFrame: 96)
        ))
        let kick = Instrument.sample(sample(
            name: "Groove Kick",
            frames: decayingSineFrames(count: 260, cycles: 4, amplitude: 0.9),
            sampleRate: 11_025,
            defaultVolume: 52,
            rootNote: Note(.c, octave: 3)
        ))
        var pattern = Pattern(id: 0, name: "Swing groove", rowCount: 64, channelCount: 4)
        let notes = [Note(.c, octave: 4), Note(.e, octave: 4), Note(.g, octave: 4), Note(.e, octave: 4)]
        for row in stride(from: 0, to: 64, by: 2) {
            pattern.rows[row].cells[0] = PatternCell(note: notes[(row / 2) % notes.count], instrument: 0, volume: 42)
        }
        for row in stride(from: 0, to: 64, by: 8) {
            pattern.rows[row].cells[1] = PatternCell(note: Note(.c, octave: 3), instrument: 1, volume: 52)
        }
        return fixture(
            id: "11-groove-swing",
            title: "OCS Smoke 11 Groove Swing",
            purpose: "Swing groove [7,5]: row lengths alternate on the fixed VBlank tick without a CIA timer.",
            instruments: [lead, kick],
            pattern: pattern,
            groove: [7, 5]
        )
    }

    /// Pattern-effect vibrato (4xy) and tremolo (7xy): a sustained note, a
    /// "0 = continue" follow-up row that must keep the same speed/depth
    /// (Paulinche_ChannelVibratoSpeed/Depth memory, not the raw per-row
    /// argument), and a plain retrigger afterward that must NOT inherit the
    /// stale wobble (Paulinche_ResetStaleVibratoTremolo). Channel 2 combines
    /// a fresh note with vibrato on the same row, which must survive the
    /// retrigger reset rather than being wiped back to 0 immediately after
    /// being set.
    private static func vibratoTremolo() -> OCSPlayerSmokeFixture {
        let lead = Instrument.sample(sample(
            name: "Vibrato Lead",
            frames: sawFrames(count: 128, amplitude: 0.7),
            sampleRate: 10_000,
            defaultVolume: 40,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let pad = Instrument.sample(sample(
            name: "Tremolo Pad",
            frames: sineFrames(count: 192, cycles: 1, amplitude: 0.55),
            sampleRate: 8_000,
            defaultVolume: 36,
            loop: SampleLoop(startFrame: 0, endFrame: 192)
        ))
        var pattern = Pattern(id: 0, name: "Vibrato Tremolo", rowCount: 64, channelCount: 4)
        // Channel 0: vibrato speed 3 depth 5, a 400 continuation row, then a
        // plain retrigger that must come out flat (no leftover wobble).
        pattern.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 40, effect: EffectCommand(code: "4", argument: 0x35))
        pattern.rows[8].cells[0] = PatternCell(effect: EffectCommand(code: "4", argument: 0x00))
        pattern.rows[16].cells[0] = PatternCell(note: Note(.e, octave: 4), instrument: 0, volume: 40)
        // Channel 1: tremolo speed 2 depth 5, a 700 continuation row, then a
        // plain retrigger that must come out flat.
        pattern.rows[24].cells[1] = PatternCell(note: Note(.g, octave: 3), instrument: 1, volume: 36, effect: EffectCommand(code: "7", argument: 0x25))
        pattern.rows[32].cells[1] = PatternCell(effect: EffectCommand(code: "7", argument: 0x00))
        pattern.rows[40].cells[1] = PatternCell(note: Note(.c, octave: 3), instrument: 1, volume: 36)
        // Channel 2: note + vibrato together on the same row -- the fresh
        // speed/depth this row sets must survive the retrigger reset.
        pattern.rows[48].cells[2] = PatternCell(note: Note(.a, octave: 3), instrument: 0, volume: 38, effect: EffectCommand(code: "4", argument: 0x46))
        return fixture(
            id: "12-vibrato-tremolo",
            title: "OCS Smoke 12 Vibrato Tremolo",
            purpose: "Pattern-effect vibrato/tremolo (4xy/7xy): 0-continuation memory and retrigger reset.",
            instruments: [lead, pad],
            pattern: pattern
        )
    }

    /// Song-flow effects Bxx (position jump) and Dxx (pattern break), which
    /// the 68k player has no runtime order-list indirection for at all before
    /// this fixture existed -- Paulinche_ProcessRow/Paulinche_ResolveSongFlow
    /// have to compute a flat Paulinche_CurrentRow target from
    /// Paulinche_OrderRowBase/RowCount. Four one-row-different patterns chained
    /// entirely by jumps into a 6-row loop: order 0 (note, then Bxx to order 2)
    /// -> order 2 (note, then Dxx to row 2 of the next order) -> order 3 (note
    /// + Bxx back to order 0). Order 1 has a note on every row and sits between
    /// 0 and 2 in the order list -- it must NEVER play; if Bxx degenerated into
    /// natural fallthrough, order 1's four notes would show up in the trigger
    /// count. Speed 6 divides the default 360-frame/60-row trace exactly into
    /// 10 complete 6-row loop cycles, so the expected trigger count is exact:
    /// 10 * 3 = 30, entirely from orders 0/2/3, none from order 1.
    private static func songFlowJumps() -> OCSPlayerSmokeFixture {
        let lead = Instrument.sample(sample(
            name: "Flow Lead",
            frames: sawFrames(count: 128, amplitude: 0.7),
            sampleRate: 10_000,
            defaultVolume: 40,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        var start = Pattern(id: 0, name: "Flow Start", rowCount: 4, channelCount: 4)
        start.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 40)
        start.rows[1].cells[0] = PatternCell(effect: EffectCommand(code: "B", argument: 2))

        var skipped = Pattern(id: 1, name: "Flow Skipped (must never play)", rowCount: 4, channelCount: 4)
        for row in 0..<4 {
            skipped.rows[row].cells[3] = PatternCell(note: Note(.c, octave: 2), instrument: 0, volume: 40)
        }

        var target = Pattern(id: 2, name: "Flow Target", rowCount: 4, channelCount: 4)
        target.rows[0].cells[1] = PatternCell(note: Note(.g, octave: 3), instrument: 0, volume: 40)
        target.rows[2].cells[1] = PatternCell(effect: EffectCommand(code: "D", argument: 0x02))

        var after = Pattern(id: 3, name: "Flow After Break", rowCount: 4, channelCount: 4)
        after.rows[2].cells[2] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 40, effect: EffectCommand(code: "B", argument: 0))

        let orders = [
            OrderEntry(patternID: start.id),
            OrderEntry(patternID: skipped.id),
            OrderEntry(patternID: target.id),
            OrderEntry(patternID: after.id),
        ]
        return OCSPlayerSmokeFixture(
            id: "13-song-flow-jumps",
            title: "OCS Smoke 13 Song Flow Jumps",
            purpose: "Bxx/Dxx: order 1 must never play; exactly 30 triggers over 360 frames.",
            song: PaulincheSong(
                title: "OCS Smoke 13 Song Flow Jumps",
                channelCount: 4,
                tempo: 125,
                speed: 6,
                orders: orders,
                patterns: [start, skipped, target, after],
                instruments: [lead]
            )
        )
    }

    private static func fastRhythmicGate() -> OCSPlayerSmokeFixture {
        let sampleLead = Instrument.sample(sample(
            name: "Fast Gate Sample",
            frames: sawFrames(count: 128, amplitude: 0.65),
            sampleRate: 9_000,
            defaultVolume: 40,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        let macroLead = Instrument.wavetable(WavetableSynthPreset.resonantSweep.instrument(name: "Fast Gate Macro"))
        var pattern = Pattern(id: 0, name: "Native Fast Gate", rowCount: 64, channelCount: 4)
        let rates = [2, 3, 4, 4]
        let masks: [[UInt8]] = [
            [0b01, 0b10],
            [0b101, 0b010],
            [0b0101, 0b1010],
            [0b0011, 0b1100],
        ]

        for row in pattern.rows.indices {
            for channel in 0..<4 {
                let instrument = channel == 3 ? 1 : 0
                let note = row == 0
                    ? Note(midiNote: Note(.c, octave: 3 + channel / 2).midiNote + channel * 3)
                    : nil
                pattern.rows[row].cells[channel] = PatternCell(
                    note: note,
                    instrument: note == nil ? nil : instrument,
                    volume: UInt8(40 - channel * 3),
                    effect: row == 0
                        ? nil
                        : .rhythmicGate(
                            multiplier: rates[channel],
                            mask: masks[channel][row % masks[channel].count]
                        )
                )
            }
        }

        return fixture(
            id: "14-fast-rhythmic-gate",
            title: "OCS Smoke 14 Fast Rhythmic Gate",
            purpose: "Native Hxx 2x/3x/4x rhythmic gates begin after four held voices, including a live wavetable macro.",
            instruments: [sampleLead, macroLead],
            pattern: pattern
        )
    }

    private static func nativeNoteOff() -> OCSPlayerSmokeFixture {
        let sampleLead = Instrument.sample(sample(
            name: "Native Release Sample",
            frames: sawFrames(count: 128, amplitude: 0.65),
            sampleRate: 9_000,
            defaultVolume: 40,
            loop: SampleLoop(startFrame: 0, endFrame: 128)
        ))
        var wavetable = WavetableSynthPreset.resonantSweep.instrument(name: "Native Release Macro")
        wavetable.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0,
            sustain: 1,
            release: 0.12
        )
        var pattern = Pattern(id: 0, name: "Native Note Off", rowCount: 64, channelCount: 4)
        for channel in 0..<4 {
            let instrument = channel.isMultiple(of: 2) ? 0 : 1
            pattern.rows[0].cells[channel] = PatternCell(
                note: Note(midiNote: Note(.c, octave: 3).midiNote + channel * 5),
                instrument: instrument,
                volume: UInt8(40 - channel * 3)
            )
            pattern.rows[4].cells[channel].effect = .nativeNoteOff(
                releaseSeconds: instrument == 0 ? 0.08 : 0.12
            )
            pattern.rows[24].cells[channel] = PatternCell(
                note: Note(midiNote: Note(.c, octave: 3).midiNote + channel * 5),
                instrument: instrument,
                volume: UInt8(40 - channel * 3)
            )
        }

        return fixture(
            id: "15-native-note-off",
            title: "OCS Smoke 15 Native Note Off",
            purpose: "Native Ixx releases four held sample/wavetable voices and later retriggers them cleanly.",
            instruments: [sampleLead, .wavetable(wavetable)],
            pattern: pattern
        )
    }

    private static func fixture(
        id: String,
        title: String,
        purpose: String,
        instruments: [Instrument],
        pattern: Pattern,
        groove: [Int] = []
    ) -> OCSPlayerSmokeFixture {
        OCSPlayerSmokeFixture(
            id: id,
            title: title,
            purpose: purpose,
            song: PaulincheSong(
                title: title,
                channelCount: 4,
                tempo: 125,
                speed: 6,
                groove: groove,
                orders: [OrderEntry(patternID: pattern.id)],
                patterns: [pattern],
                instruments: instruments
            )
        )
    }

    private static func sample(
        name: String,
        frames: [Float],
        sampleRate: Double,
        defaultVolume: UInt8,
        rootNote: Note = Note(.c, octave: 4),
        loop: SampleLoop? = nil
    ) -> SampleInstrument {
        SampleInstrument(
            name: name,
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: sampleRate, channelCount: 1),
            frames: frames,
            source: SampleSource(kind: .created),
            defaultVolume: defaultVolume,
            rootNote: rootNote,
            loop: loop
        )
    }

    private static func squareFrames(count: Int) -> [Float] {
        (0..<count).map { index in index < count / 2 ? 0.65 : -0.65 }
    }

    private static func sineFrames(count: Int, cycles: Double, amplitude: Float) -> [Float] {
        (0..<count).map { index in
            let phase = (Double(index) / Double(max(1, count))) * cycles * Double.pi * 2
            return Float(sin(phase)) * amplitude
        }
    }

    private static func decayingSineFrames(count: Int, cycles: Double, amplitude: Float) -> [Float] {
        (0..<count).map { index in
            let progress = Double(index) / Double(max(1, count - 1))
            let phase = progress * cycles * Double.pi * 2
            return Float(sin(phase) * pow(1 - progress, 2)) * amplitude
        }
    }

    private static func sawFrames(count: Int, amplitude: Float) -> [Float] {
        (0..<count).map { index in
            let phase = Float(index) / Float(max(1, count))
            return ((phase * 2) - 1) * amplitude
        }
    }

    private static func softSquareFrames(count: Int, amplitude: Float) -> [Float] {
        (0..<count).map { index in
            let phase = Double(index) / Double(max(1, count))
            return Float(tanh(sin(phase * Double.pi * 2) * 3.0)) * amplitude
        }
    }

    private static func noiseFrames(count: Int, amplitude: Float, seed: UInt32) -> [Float] {
        var state = seed
        return (0..<count).map { index in
            state = (1664525 &* state) &+ 1013904223
            let raw = Float(Int((state >> 16) & 0xffff) - 32768) / 32768
            let decay = Float(count - index) / Float(max(1, count))
            return raw * amplitude * decay
        }
    }
}
