import Foundation

public enum WavetablePatternTimbre {
    /// Only local instrument memory is exportable in a shared pattern table.
    /// Target Lab rejects pattern-clock triggers relying on order-dependent
    /// instrument memory rather than silently exporting the wrong phase.
    public static func anchors(song: PaulincheSong, instrumentIndex: Int) -> [Int] {
        var anchors = Set<Int>()
        for pattern in song.patterns {
            var memory: [Int: Int] = [:]
            for (rowIndex, row) in pattern.rows.enumerated() {
                for (channel, cell) in row.cells.enumerated() {
                    if let selected = cell.instrument { memory[channel] = selected }
                    if cell.note != nil, memory[channel] == instrumentIndex {
                        anchors.insert(WavetableTimbreClock.patternTick(row: rowIndex, baseSpeed: song.speed, groove: song.groove))
                    }
                }
            }
        }
        return anchors.sorted()
    }

    public static func macroBytes(song: PaulincheSong) -> Int {
        song.instruments.enumerated().reduce(0) { total, pair in
            guard case let .wavetable(wave) = pair.element,
                  wave.synthProgram.timbreClock == .pattern else { return total }
            let base = WavetableMacroCompiler.compile(wave.resolvingBeatSyncedRates(
                ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: song.speed, groove: song.groove)
            ))
            var unique = [base]
            for anchor in anchors(song: song, instrumentIndex: pair.offset) {
                let variant = base.anchoringTimbre(atTick: anchor)
                if !unique.contains(variant) { unique.append(variant) }
            }
            return total + unique.reduce(0) { $0 + 8 + $1.entries.count * 6 }
        }
    }

    static func findings(song: PaulincheSong) -> [TargetFinding] {
        let indices = Set(song.instruments.indices.filter { index in
            guard case let .wavetable(wave) = song.instruments[index] else { return false }
            return wave.synthProgram.timbreClock == .pattern
        })
        guard !indices.isEmpty else { return [] }
        var reasons = Set<String>()
        if Set(song.groove).count > 1,
           song.patterns.contains(where: { $0.rows.count % song.groove.count != 0 }) {
            reasons.insert("Pattern-clock export requires pattern lengths aligned to the groove cycle.")
        }
        for index in indices {
            if case let .wavetable(wave) = song.instruments[index], wave.attack != nil {
                reasons.insert("Pattern-clock export currently requires a wavetable without a PCM attack.")
            }
        }
        var inherited: [Int: Int] = [:]
        for order in song.orders {
            guard let pattern = song.patterns.first(where: { $0.id == order.patternID }) else { continue }
            var local: [Int: Int] = [:]
            for row in pattern.rows {
                for (channel, cell) in row.cells.enumerated() {
                    if let index = cell.instrument {
                        local[channel] = index
                        inherited[channel] = index
                    }
                    if cell.note != nil, local[channel] == nil,
                       let index = inherited[channel], indices.contains(index) {
                        reasons.insert("Pattern-clock notes must select their instrument within each pattern before the first trigger.")
                    }
                    if let effect = cell.effect, effect.code.uppercased() == "F",
                       effect.argument > 0, effect.argument < 32, Int(effect.argument) != song.speed,
                       song.groove.isEmpty {
                        reasons.insert("Pattern-clock export requires a fixed speed or an explicit groove.")
                    }
                }
            }
        }
        return reasons.sorted().map {
            TargetFinding(severity: .error, subject: "Pattern timbre clock", message: $0,
                suggestion: "Use Note clock or adjust the pattern for deterministic OCS phase.")
        }
    }
}
