import Foundation

/// "Tied Lines": a rolling sixteenth line, first retriggered on every row,
/// then with `L00` ties, so the scan, vibrato and phase run on through the
/// phrase. A lead mixes ties and glides; the arpeggio ties across its chord
/// changes and never restarts its sequence.
enum TiedLines {
    static let title = "Tied Lines"

    private enum Voice {
        static let rolling = 0, lead = 1, arp = 2, kick = 3, snare = 4, hat = 5
    }

    private enum Step {
        case note, tie, glide
    }

    static func make() -> PaulincheSong {
        var ids = DemoIDs(prefix: "54494544-4C49-4E45-5300")
        let instruments = makeInstruments(&ids)
        let firstHalf = [4, 0, 7, 2]
        let secondHalf = [9, 4, 0, 11]
        let progressions = [firstHalf, firstHalf, firstHalf, secondHalf, firstHalf, firstHalf, [4, 0, 9, 4]]
        let names = ["Retriggered", "Tied", "Lines", "Crossing", "Swell", "Lines Again", "Coda"]
        var patterns: [Pattern] = []
        for (index, roots) in progressions.enumerated() {
            var pattern = Pattern(id: index, name: names[index], rowCount: 64)
            for (bar, root) in roots.enumerated() {
                rollingLine(&pattern, base: bar * 16, root: root, tied: index != 0,
                            swell: index == 4, retrigger: bar == 0 || index == 6 && bar == 2)
                if index >= 2 { arpeggio(&pattern, base: bar * 16, root: root, first: bar == 0) }
                drums(&pattern, base: bar * 16, section: index, bar: bar)
            }
            lead(&pattern, section: index)
            patterns.append(pattern)
        }
        for channel in 0..<3 {
            patterns[6].rows[60].cells[channel] = PatternCell(effect: .nativeNoteOff(releaseSeconds: 0.5))
        }
        return PaulincheSong(title: "\(title) - Legato Tie Demo", channelCount: 4, tempo: 125, speed: 4,
                             orders: patterns.map { OrderEntry(patternID: $0.id) },
                             patterns: patterns, instruments: instruments)
    }

    private static func makeInstruments(_ ids: inout DemoIDs) -> [Instrument] {
        let tide = DemoSources.tideTone(cycles: 150, cycle: 32)
        var instruments = [
            DemoInstruments.scan(&ids, name: "Rolling Glass", color: .cyan, source: Array(tide.prefix(40 * 32)),
                                 sourceName: "Tide tone, 32-sample cycle", window: 32, stride: 4, frames: 160, level: 0.75) {
                $0.stepSequence = DemoInstruments.volumeLane([44])
                $0.vibrato = WavetablePitchModulation(isEnabled: true, shape: .sine, rate: 5.5, depthSemitones: 0.14,
                                                      delayDuration: 0.5, fadeInDuration: 0.5)
            },
            DemoInstruments.scan(&ids, name: "Tie Lead", color: .yellow, source: tide, sourceName: "Tide tone, 32-sample cycle",
                                 window: 32, stride: 32, frames: 150, level: 0.9) {
                $0.amplitudeEnvelope = WavetableAmplitudeEnvelope(isEnabled: true, attack: 0.03, decay: 0.5, sustain: 0.75, release: 0.3)
                $0.vibrato = WavetablePitchModulation(isEnabled: true, shape: .sine, rate: 5.2, depthSemitones: 0.28,
                                                      delayDuration: 0.3, fadeInDuration: 0.4)
            },
            DemoInstruments.scan(&ids, name: "Tied Arp", color: .green, source: DemoSources.openingSaw(cycles: 120, cycle: 32),
                                 sourceName: "Opening saw, 32-sample cycle", window: 32, stride: 32, frames: 120,
                                 ticksPerFrame: 2, level: 0.7) {
                $0.stepSequence = InstrumentStepSequence(
                    isEnabled: true, ticksPerStep: 2, loopStart: 0,
                    steps: [0, 7, 12, 19, 12, 7].enumerated().map { .init(id: $0.offset, pitch: $0.element, volume: 34) })
            },
        ]
        instruments += DemoInstruments.drums(&ids)
        return instruments
    }

    private static func rollingLine(_ pattern: inout Pattern, base: Int, root: Int, tied: Bool, swell: Bool, retrigger: Bool) {
        let minor = root == 4 || root == 9
        let figure = minor
            ? [0, 7, 12, 7, 3, 7, 12, 15, 12, 7, 3, 7, 0, 7, 10, 7]
            : [0, 7, 12, 7, 4, 7, 12, 16, 12, 7, 4, 7, 0, 7, 11, 7]
        for (row, offset) in figure.enumerated() {
            let note = root + 48 + offset
            let isTie = tied && !(row == 0 && retrigger)
            let volume: UInt8? = swell ? UInt8(16 + row * 2) : (row == 0 ? 44 : nil)
            pattern.put(base + row, 0, note, isTie ? nil : Voice.rolling, volume: volume,
                        effect: isTie ? .legato() : nil)
        }
    }

    private static func arpeggio(_ pattern: inout Pattern, base: Int, root: Int, first: Bool) {
        pattern.put(base, 2, root + 36, first ? Voice.arp : nil, volume: first ? 48 : nil,
                    effect: first ? nil : .legato())
    }

    private static func lead(_ pattern: inout Pattern, section: Int) {
        let phrases: [[(Int, Int, Step)]] = [
            [(0, 71, .note), (4, 76, .tie), (8, 79, .tie), (10, 78, .tie), (12, 76, .tie),
             (16, 76, .note), (20, 72, .glide), (24, 74, .tie), (28, 76, .tie),
             (32, 79, .note), (36, 78, .tie), (38, 76, .tie), (40, 74, .tie), (44, 71, .glide),
             (48, 74, .note), (52, 78, .tie), (56, 79, .tie), (60, 78, .glide)],
            [(0, 76, .note), (4, 72, .tie), (8, 69, .tie), (12, 72, .glide),
             (16, 71, .note), (20, 76, .tie), (24, 79, .tie), (28, 78, .tie),
             (32, 76, .note), (36, 72, .glide), (44, 74, .tie),
             (48, 75, .note), (52, 78, .tie), (56, 71, .glide), (60, 75, .tie)],
            [(0, 76, .note), (16, 79, .tie), (32, 78, .tie), (48, 74, .tie)],
            [(0, 76, .note), (8, 74, .tie), (16, 72, .tie), (32, 71, .tie), (48, 64, .glide)],
        ]
        let phrase: [(Int, Int, Step)]
        switch section {
            case 2, 5: phrase = phrases[0]
            case 3: phrase = phrases[1]
            case 4: phrase = phrases[2]
            case 6: phrase = phrases[3]
            default: return
        }
        for (index, (row, note, step)) in phrase.enumerated() {
            let end = index + 1 < phrase.count ? phrase[index + 1].0 : 64
            switch step {
                case .note:
                    pattern.put(row, 1, note, Voice.lead, volume: 50)
                case .tie:
                    pattern.put(row, 1, note, effect: .legato())
                case .glide:
                    let source = phrase[index - 1].1
                    let distance = abs(Double(Note(midiNote: note)!.amigaPeriod) - Double(Note(midiNote: source)!.amigaPeriod))
                    let rows = min(3, end - row)
                    let rate = distance / Double(rows * 4 - 1)
                    pattern.put(row, 1, note, effect: .preciseTonePortamento(rate: rate))
                    for continuation in (row + 1)..<(row + rows) {
                        pattern.put(continuation, 1, effect: .preciseTonePortamento(rate: rate, continuePreviousRate: true))
                    }
            }
        }
    }

    private static func drums(_ pattern: inout Pattern, base: Int, section: Int, bar: Int) {
        switch section {
            case 0:
                for row in [0, 8] { pattern.put(base + row, 3, 30, Voice.kick, volume: 60) }
            case 1:
                for row in [0, 8] { pattern.put(base + row, 3, 30, Voice.kick, volume: 60) }
                for row in [2, 6, 10, 14] { pattern.put(base + row, 3, 76, Voice.hat, volume: 32) }
            case 4:
                for row in [2, 6, 10, 14] { pattern.put(base + row, 3, 76, Voice.hat, volume: 24) }
            case 6:
                if bar < 2 { pattern.put(base, 3, 30, Voice.kick, volume: 56) }
            default:
                let kicks: Set<Int> = section == 3 ? [0, 8, 10] : [0, 8]
                for row in 0..<16 {
                    if kicks.contains(row) {
                        pattern.put(base + row, 3, 30, Voice.kick, volume: 64)
                    } else if row == 4 || row == 12 {
                        pattern.put(base + row, 3, 50, Voice.snare, volume: 52)
                    } else if row % 2 == 0 {
                        pattern.put(base + row, 3, 76, Voice.hat, volume: 30)
                    }
                }
        }
    }
}
