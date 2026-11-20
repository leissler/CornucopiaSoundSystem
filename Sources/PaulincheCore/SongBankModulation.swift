import Foundation

/// A song-tick timeline selecting a precomputed wavetable frame. It overrides
/// bank motion only; note envelopes, tracker pitch and oscillator phase remain independent.
public struct SongBankModulation: Codable, Equatable, Sendable {
    public struct Point: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID
        public var tick: Int
        public var position: Double
        /// Hold this point until the next, instead of interpolating towards it.
        public var hold: Bool

        public init(id: UUID = UUID(), tick: Int, position: Double, hold: Bool = false) {
            self.id = id
            self.tick = max(0, tick)
            self.position = position.isFinite ? min(1, max(0, position)) : 0
            self.hold = hold
        }
    }

    public var instrumentID: UUID
    public var isEnabled: Bool
    public var points: [Point]
    /// If set, the final point ends a loop beginning at this tick. Earlier
    /// points form a one-shot introduction. Without a loop the final value holds.
    public var loopStartTick: Int?

    public init(instrumentID: UUID, isEnabled: Bool = true, points: [Point], loopStartTick: Int? = nil) {
        self.instrumentID = instrumentID
        self.isEnabled = isEnabled
        self.points = points
        self.loopStartTick = loopStartTick
        self = normalized()
    }

    public func normalized() -> Self {
        var result = self
        var byTick: [Int: Point] = [:]
        for point in points {
            let p = Point(id: point.id, tick: point.tick, position: point.position, hold: point.hold)
            byTick[p.tick] = p
        }
        result.points = byTick.values.sorted { $0.tick < $1.tick }
        if let start = loopStartTick, let end = result.points.last?.tick, start >= 0, start < end {
            result.loopStartTick = start
        } else {
            result.loopStartTick = nil
        }
        return result
    }

    public func position(atTick tick: Int) -> Double? {
        guard isEnabled, let first = points.first, let last = points.last else { return nil }
        var time = max(0, tick)
        if let start = loopStartTick, last.tick > start, time >= last.tick {
            time = start + (time - start) % (last.tick - start)
        }
        if time <= first.tick { return first.position }
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            if time < b.tick {
                if a.hold { return a.position }
                return a.position + (b.position - a.position) * Double(time - a.tick) / Double(b.tick - a.tick)
            }
        }
        return last.position
    }
}

/// Prepared outside the sample loop. Repeated order slots have distinct song
/// positions; transport loops and seeks return to those positions deterministically.
public struct SongBankModulationPlan: Sendable {
    public struct Row: Sendable {
        public var order: Int
        public var repetition: Int
        public var row: Int
        public var tick: Int
        public var ticks: Int
    }
    public private(set) var rows: [Row] = []
    public private(set) var totalTicks: Int = 0
    private struct Address: Hashable, Sendable {
        var order: Int
        var repetition: Int
        var row: Int
    }
    private var rowIndices: [Address: Int] = [:]
    private var tracks: [UUID: SongBankModulation] = [:]
    public var isEmpty: Bool { tracks.isEmpty }

    public init(song: PaulincheSong) {
        for track in song.bankModulations where track.isEnabled && !track.points.isEmpty {
            tracks[track.instrumentID] = track.normalized()
        }
        guard !tracks.isEmpty else { return }
        var streamRow = 0
        var speed = song.speed
        for (order, entry) in song.orders.enumerated() {
            guard let pattern = song.patterns.first(where: { $0.id == entry.patternID }) else { continue }
            for repetition in 0..<max(1, entry.repeatCount) {
                for (row, content) in pattern.rows.enumerated() {
                    for cell in content.cells {
                        if let fx = cell.effect, fx.code.uppercased() == "F", fx.argument > 0, fx.argument < 32 {
                            speed = Int(fx.argument)
                        }
                    }
                    let ticks = PlaybackTiming.effectiveTicksPerRow(baseSpeed: speed, groove: song.groove, rowStreamIndex: streamRow)
                    rowIndices[Address(order: order, repetition: repetition, row: row)] = rows.count
                    rows.append(Row(order: order, repetition: repetition, row: row, tick: totalTicks, ticks: ticks))
                    totalTicks += ticks
                    streamRow += 1
                }
            }
        }
    }

    public func rowStreamIndex(order: Int, repetition: Int, row: Int) -> Int? {
        rowIndices[Address(order: order, repetition: repetition, row: row)]
    }

    public func tick(order: Int, repetition: Int = 0, row: Int) -> Int {
        guard let index = rowStreamIndex(order: order, repetition: repetition, row: row) else { return 0 }
        return rows[index].tick
    }

    public func frameIndex(instrument: Instrument?, atTick tick: Int) -> Int? {
        guard case let .wavetable(wave) = instrument,
              let position = tracks[wave.id]?.position(atTick: tick) else { return nil }
        return Int((position * Double(max(0, wave.frameCount - 1))).rounded())
    }

    public static func findings(song: PaulincheSong) -> [TargetFinding] {
        let active = song.bankModulations.filter { $0.isEnabled && !$0.points.isEmpty }
        guard !active.isEmpty else { return [] }
        var reasons = Set<String>()
        let expandedRows = song.orders.reduce(0) { count, entry in
            count + (song.patterns.first { $0.id == entry.patternID }?.rows.count ?? 0) * max(1, entry.repeatCount)
        }
        if expandedRows > 8192 {
            reasons.insert("Song bank modulation export supports at most 8192 expanded arrangement rows.")
        }
        if Set(active.map(\.instrumentID)).count != active.count {
            reasons.insert("Only one enabled song bank modulation is allowed per instrument.")
        }
        for track in active {
            guard let instrument = song.instruments.first(where: { $0.id == track.instrumentID }),
                  case let .wavetable(wave) = instrument, wave.attack == nil else {
                reasons.insert("Song bank modulation requires a pure wavetable instrument without a PCM attack.")
                continue
            }
        }
        for pattern in song.patterns {
            for row in pattern.rows {
                for cell in row.cells {
                    if cell.instrument != nil, cell.note == nil {
                        reasons.insert("Song bank modulation export currently requires instrument changes to share a note trigger.")
                    }
                    guard let fx = cell.effect else { continue }
                    if cell.instrument != nil, ["3", "5", "G", EffectCommand.legatoCode].contains(fx.code.uppercased()) {
                        reasons.insert("Song bank modulation export currently requires instrument changes to use a fresh note, without tone portamento.")
                    }
                    let code = fx.code.uppercased()
                    if code == "F", fx.argument > 0, fx.argument < 32,
                       song.groove.isEmpty, Int(fx.argument) != song.speed {
                        reasons.insert("Song bank modulation export requires fixed speed or an explicit groove.")
                    }
                    if ["B", "D"].contains(code) || (code == "E" && [6, 14].contains(Int(fx.argument >> 4))) {
                        reasons.insert("Song bank modulation export currently requires a linear arrangement without pattern jumps, internal loops or pattern delays.")
                    }
                }
            }
        }
        return reasons.sorted().map { TargetFinding(severity: .error, subject: "Song bank modulation", message: $0, suggestion: "Use arrangement repeats and modulation loops, or disable the song modulation.") }
    }

    /// Conservative four-channel tick table plus one pointer per expanded row.
    public static func exportBytes(song: PaulincheSong) -> Int {
        let plan = Self(song: song)
        return plan.isEmpty ? 0 : plan.totalTicks * 8 + plan.rows.count * 4 + 4
    }
}
