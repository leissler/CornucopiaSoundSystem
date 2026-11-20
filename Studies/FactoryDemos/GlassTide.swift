import Foundation

/// "Glass Tide": every voice is a window bank scanning computed PCM, one
/// window per PAL tick. Pad and bass ride long sample scans, the arpeggio
/// walks a 48-sample window through one cycle in overlapping steps (shared
/// span on OCS), and the drums are scanned grains and noise.
enum GlassTide {
    static let title = "Glass Tide"

    private enum Voice {
        static let pad = 0, arp = 1, bass = 2, kick = 3, snare = 4, hat = 5
    }

    private struct Chord {
        var root: Int
        var minor: Bool
    }

    static func make() -> PaulincheSong {
        var ids = DemoIDs(prefix: "474C4153-5354-4944-4500")
        let instruments = makeInstruments(&ids)
        let progressions: [[Chord]] = [
            [.init(root: 9, minor: true), .init(root: 5, minor: false), .init(root: 0, minor: false), .init(root: 7, minor: false)],
            [.init(root: 9, minor: true), .init(root: 5, minor: false), .init(root: 0, minor: false), .init(root: 7, minor: false)],
            [.init(root: 9, minor: true), .init(root: 5, minor: false), .init(root: 0, minor: false), .init(root: 7, minor: false)],
            [.init(root: 2, minor: true), .init(root: 9, minor: true), .init(root: 10, minor: false), .init(root: 4, minor: false)],
            [.init(root: 5, minor: false), .init(root: 7, minor: false), .init(root: 9, minor: true), .init(root: 9, minor: true)],
            [.init(root: 9, minor: true), .init(root: 5, minor: false), .init(root: 7, minor: false), .init(root: 9, minor: true)],
        ]
        let names = ["Low Tide", "Undertow", "Surf", "Crosscurrent", "Slack Water", "Ebb"]
        var patterns: [Pattern] = []
        for (index, chords) in progressions.enumerated() {
            var pattern = Pattern(id: index, name: names[index], rowCount: 64)
            for (bar, chord) in chords.enumerated() {
                let base = bar * 16
                pad(&pattern, base: base, chord: chord, volume: index == 0 && bar == 0 ? 30 : 40)
                arpeggio(&pattern, base: base, chord: chord, sparse: index == 0)
                if index >= 1, index != 4 { bass(&pattern, base: base, chord: chord, busy: index >= 2) }
                if index == 4, bar >= 2 { bass(&pattern, base: base, chord: chord, busy: false) }
                drums(&pattern, base: base, section: index, bar: bar)
            }
            patterns.append(pattern)
        }
        // A clean ending: hold the last pad chord, release everything.
        for channel in 0..<4 {
            patterns[5].rows[60].cells[channel] = PatternCell(effect: .nativeNoteOff(releaseSeconds: 0.6))
            for row in 61..<64 { patterns[5].rows[row].cells[channel] = PatternCell() }
        }
        return PaulincheSong(title: "\(title) - Window Bank Demo", channelCount: 4, tempo: 125, speed: 5,
                             orders: patterns.map { OrderEntry(patternID: $0.id) },
                             patterns: patterns, instruments: instruments)
    }

    private static func makeInstruments(_ ids: inout DemoIDs) -> [Instrument] {
        let tide = DemoSources.tideTone(cycles: 150)
        var instruments = [
            DemoInstruments.scan(&ids, name: "Tide Pad", color: .cyan, source: tide, sourceName: "Tide tone",
                                 window: 64, stride: 64, frames: 150, level: 0.8) {
                $0.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.12, decay: 0.8, sustain: 0.65, release: 0.5)
                $0.vibrato = WavetablePitchModulation(isEnabled: true, shape: .sine, rate: 4.8, depthSemitones: 0.14,
                                                      delayDuration: 0.5, fadeInDuration: 0.4)
            },
            DemoInstruments.scan(&ids, name: "Glass Arp", color: .azure, source: Array(tide.prefix(12 * 64)),
                                 sourceName: "Tide tone, first cycles", window: 48, stride: 4, frames: 100,
                                 loopMode: .pingPong, level: 0.85) {
                $0.timbreClock = .pattern
                $0.stepSequence = DemoInstruments.volumeLane([52, 48, 44, 40, 36, 33, 30, 27, 24, 22, 20, 18], ticksPerStep: 2)
            },
            DemoInstruments.scan(&ids, name: "Tide Bass", color: .violet, source: DemoSources.openingSaw(cycles: 80),
                                 sourceName: "Opening saw", window: 64, stride: 64, frames: 80) {
                $0.stepSequence = DemoInstruments.volumeLane([62, 60, 58, 56, 54, 52, 50, 48, 46, 44, 42, 40, 38], ticksPerStep: 3)
            },
        ]
        instruments += DemoInstruments.drums(&ids)
        return instruments
    }

    private static func pad(_ pattern: inout Pattern, base: Int, chord: Chord, volume: UInt8) {
        var note = chord.root + 48 + (chord.minor ? 3 : 4)
        if note < 55 { note += 12 }
        pattern.put(base, 1, note, Voice.pad, volume: volume)
    }

    private static func arpeggio(_ pattern: inout Pattern, base: Int, chord: Chord, sparse: Bool) {
        let arp = EffectCommand(code: "0", argument: chord.minor ? 0x37 : 0x47)
        for row in 0..<16 {
            let trigger = sparse ? row % 8 == 0 : row % 4 == 0
            pattern.put(base + row, 2, trigger ? chord.root + 48 : nil, trigger ? Voice.arp : nil,
                        volume: trigger ? (row == 0 ? 46 : 38) : nil, effect: arp)
        }
    }

    private static func bass(_ pattern: inout Pattern, base: Int, chord: Chord, busy: Bool) {
        let root = chord.root + 36
        let figure: [(Int, Int)] = busy
            ? [(0, 0), (4, 0), (6, 12), (8, 0), (11, 7), (14, 12)]
            : [(0, 0), (8, 0), (11, 7)]
        for (row, offset) in figure {
            pattern.put(base + row, 0, root + offset, Voice.bass, volume: row == 0 ? 60 : 50)
        }
    }

    private static func drums(_ pattern: inout Pattern, base: Int, section: Int, bar: Int) {
        guard section >= 2 || (section == 1 && bar >= 2) else { return }
        if section == 4 {
            if bar >= 2 { pattern.put(base, 3, 30, Voice.kick, volume: 56) }
            for row in [4, 12] { pattern.put(base + row, 3, 76, Voice.hat, volume: 26) }
            return
        }
        let kicks: Set<Int> = section == 3 || section == 5 ? [0, 8, 10] : [0, 8]
        for row in 0..<16 {
            if kicks.contains(row) {
                pattern.put(base + row, 3, 30, Voice.kick, volume: 64)
            } else if row == 4 || row == 12, section >= 2 {
                pattern.put(base + row, 3, 50, Voice.snare, volume: 54)
            } else if row % 2 == 0 {
                pattern.put(base + row, 3, 76, Voice.hat, volume: row % 4 == 2 ? 40 : 28)
            }
        }
    }
}
