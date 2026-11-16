import Foundation

public enum PatternContinuationStrategy: String, Equatable, Sendable {
    case matchedCycle
    case transposedCycle
    case repeatedPhrase
}

public struct PatternContinuationAnalysis: Equatable, Sendable {
    public var strategy: PatternContinuationStrategy
    public var phraseLength: Int
    public var pitchDelta: Int
    public var confidence: Double
    public var historyRowCount: Int
    public var droppedEffectCount: Int

    public init(
        strategy: PatternContinuationStrategy,
        phraseLength: Int,
        pitchDelta: Int,
        confidence: Double,
        historyRowCount: Int,
        droppedEffectCount: Int
    ) {
        self.strategy = strategy
        self.phraseLength = max(1, phraseLength)
        self.pitchDelta = pitchDelta
        self.confidence = min(1, max(0, confidence))
        self.historyRowCount = max(0, historyRowCount)
        self.droppedEffectCount = max(0, droppedEffectCount)
    }
}

public struct PatternContinuationPlan: Equatable, Sendable {
    public var patternID: Pattern.ID
    public var channel: Int
    public var targetRows: Range<Int>
    public var analysis: PatternContinuationAnalysis
    public var edits: [PatternCompositionCellEdit]

    public init(
        patternID: Pattern.ID,
        channel: Int,
        targetRows: Range<Int>,
        analysis: PatternContinuationAnalysis,
        edits: [PatternCompositionCellEdit]
    ) {
        self.patternID = patternID
        self.channel = channel
        self.targetRows = targetRows
        self.analysis = analysis
        self.edits = edits
    }
}

public enum PatternContinuationToolError: Error, Equatable, Sendable {
    case invalidSource
    case invalidTargetRange
    case insufficientHistory
    case noContinuableEvents
    case occupiedTarget(row: Int, channel: Int)
    case noteOutOfRange(midiNote: Int)
}

public enum PatternContinuationTools {
    public static let defaultHistoryRowLimit = 128
    public static let maximumDetectedPhraseLength = 32

    public static func plan(
        in song: PaulincheSong,
        from source: PatternTimelineLocation,
        targetRows explicitTargetRows: Range<Int>? = nil,
        historyRowLimit: Int = defaultHistoryRowLimit
    ) throws -> PatternContinuationPlan {
        guard song.orders.indices.contains(source.order),
              source.orderIteration < song.repeatCount(forOrder: source.order),
              song.orders[source.order].patternID == source.patternID,
              let patternIndex = song.patterns.firstIndex(where: { $0.id == source.patternID }),
              song.patterns[patternIndex].rows.indices.contains(source.row),
              song.patterns[patternIndex].rows[source.row].cells.indices.contains(source.channel)
        else {
            throw PatternContinuationToolError.invalidSource
        }

        let pattern = song.patterns[patternIndex]
        let history = historyRows(
            in: song,
            before: source,
            limit: max(1, historyRowLimit)
        )
        guard !history.isEmpty else {
            throw PatternContinuationToolError.insufficientHistory
        }

        let candidate = bestCandidate(in: history, cursorRow: source.row)
        guard let candidate else {
            throw PatternContinuationToolError.noContinuableEvents
        }

        let targetRows: Range<Int>
        if let explicitTargetRows {
            guard explicitTargetRows.lowerBound == source.row,
                  explicitTargetRows.upperBound <= pattern.rows.count,
                  !explicitTargetRows.isEmpty
            else {
                throw PatternContinuationToolError.invalidTargetRange
            }
            targetRows = explicitTargetRows
        } else {
            guard source.row < pattern.rows.count else {
                throw PatternContinuationToolError.invalidTargetRange
            }
            targetRows = source.row..<pattern.rows.count
        }

        for row in targetRows {
            let cell = pattern.rows[row].cells[source.channel]
            guard cell.isEmpty else {
                throw PatternContinuationToolError.occupiedTarget(row: row, channel: source.channel)
            }
        }

        let sourceStart = history.count - candidate.period
        var edits: [PatternCompositionCellEdit] = []
        var droppedEffectCount = 0

        for (offset, targetRow) in targetRows.enumerated() {
            let sourceOffset = offset % candidate.period
            let sourceRow = history[sourceStart + sourceOffset]
            let cycle = (offset / candidate.period) + 1
            let pitchDelta = candidate.pitchDelta * cycle
            let replacement = try transposed(sourceRow.cell, by: pitchDelta)

            if sourceRow.droppedUnsafeEffect {
                droppedEffectCount += 1
            }
            guard !replacement.isEmpty else { continue }

            edits.append(PatternCompositionCellEdit(
                patternID: pattern.id,
                row: targetRow,
                channel: source.channel,
                originalCell: pattern.rows[targetRow].cells[source.channel],
                replacementCell: replacement
            ))
        }

        guard !edits.isEmpty else {
            throw PatternContinuationToolError.noContinuableEvents
        }

        return PatternContinuationPlan(
            patternID: pattern.id,
            channel: source.channel,
            targetRows: targetRows,
            analysis: PatternContinuationAnalysis(
                strategy: candidate.strategy,
                phraseLength: candidate.period,
                pitchDelta: candidate.pitchDelta,
                confidence: candidate.confidence,
                historyRowCount: history.count,
                droppedEffectCount: droppedEffectCount
            ),
            edits: edits
        )
    }

    @discardableResult
    public static func apply(_ plan: PatternContinuationPlan, to song: inout PaulincheSong) -> Bool {
        PatternCompositionEditApplier.apply(plan.edits, to: &song)
    }

    private static func historyRows(
        in song: PaulincheSong,
        before source: PatternTimelineLocation,
        limit: Int
    ) -> [ContinuationHistoryRow] {
        var rows: [ContinuationHistoryRow] = []
        var state = ContinuationChannelState()

        for orderIndex in 0...source.order {
            guard let pattern = pattern(forOrder: orderIndex, in: song) else { continue }
            let iterationCount = song.repeatCount(forOrder: orderIndex)

            for iteration in 0..<iterationCount {
                if orderIndex == source.order, iteration > source.orderIteration {
                    break
                }
                for rowIndex in pattern.rows.indices {
                    if orderIndex == source.order,
                       iteration == source.orderIteration,
                       rowIndex >= source.row {
                        return Array(rows.suffix(limit))
                    }
                    guard pattern.rows[rowIndex].cells.indices.contains(source.channel) else { continue }
                    rows.append(state.normalized(pattern.rows[rowIndex].cells[source.channel]))
                }
            }
        }
        return Array(rows.suffix(limit))
    }

    private static func bestCandidate(
        in history: [ContinuationHistoryRow],
        cursorRow: Int
    ) -> ContinuationCandidate? {
        let maximumPeriod = min(maximumDetectedPhraseLength, history.count - 1)
        var candidates: [ContinuationCandidate] = []

        if maximumPeriod >= 1 {
            for period in 1...maximumPeriod {
                if let candidate = candidate(period: period, history: history) {
                    candidates.append(candidate)
                }
            }
        }

        if let detected = candidates.max(by: { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.period > rhs.period
            }
            return lhs.score < rhs.score
        }) {
            return detected
        }

        let maximumFallback = min(16, history.count)
        let preferredPeriods = [16, 8, 4, 2, 1].filter { $0 <= maximumFallback }
        let aligned = preferredPeriods.first { period in
            cursorRow % period == 0 && history.suffix(period).contains(where: \.hasContinuableContent)
        }
        let period = aligned ?? preferredPeriods.first { period in
            history.suffix(period).contains(where: \.hasContinuableContent)
        }
        guard let period else { return nil }

        return ContinuationCandidate(
            period: period,
            pitchDelta: 0,
            strategy: .repeatedPhrase,
            confidence: 0.5,
            score: 0
        )
    }

    private static func candidate(
        period: Int,
        history: [ContinuationHistoryRow]
    ) -> ContinuationCandidate? {
        let availableComparisonCount = history.count - period
        let minimumComparisonCount = min(2, period)
        guard availableComparisonCount >= minimumComparisonCount else { return nil }

        let comparisonCount = min(availableComparisonCount, period * 3)
        let comparisonStart = history.count - comparisonCount
        var pitchDeltas: [Int] = []
        var informativePairCount = 0
        var exactFieldMatches = 0
        var comparedFields = 0

        for currentIndex in comparisonStart..<history.count {
            let previous = history[currentIndex - period]
            let current = history[currentIndex]
            let previousNote = previous.cell.note
            let currentNote = current.cell.note

            guard (previousNote == nil) == (currentNote == nil) else { return nil }
            if let previousNote, let currentNote {
                pitchDeltas.append(currentNote.midiNote - previousNote.midiNote)
                informativePairCount += 1
            } else if previous.hasContinuableContent || current.hasContinuableContent {
                informativePairCount += 1
            }

            compare(previous.cell.instrument, current.cell.instrument, matches: &exactFieldMatches, total: &comparedFields)
            compare(previous.effectiveInstrument, current.effectiveInstrument, matches: &exactFieldMatches, total: &comparedFields)
            compare(previous.cell.volume, current.cell.volume, matches: &exactFieldMatches, total: &comparedFields)
            compare(previous.cell.effect, current.cell.effect, matches: &exactFieldMatches, total: &comparedFields)
        }

        guard informativePairCount > 0 else { return nil }
        let uniquePitchDeltas = Set(pitchDeltas)
        guard uniquePitchDeltas.count <= 1 else { return nil }
        let pitchDelta = uniquePitchDeltas.first ?? 0
        guard abs(pitchDelta) <= 24 else { return nil }

        let coverage = Double(comparisonCount) / Double(period)
        let exactRatio = comparedFields > 0
            ? Double(exactFieldMatches) / Double(comparedFields)
            : 1
        let informationDensity = Double(informativePairCount) / Double(comparisonCount)
        let musicalLengthBonus = [4, 8, 16, 32].contains(period) ? 0.2 : 0
        let stationaryBonus = pitchDelta == 0 ? 0.1 : 0
        let score = (coverage * 4)
            + (informationDensity * 2)
            + (exactRatio * 2)
            + musicalLengthBonus
            + stationaryBonus
        let confidence = min(0.99, 0.58 + min(0.24, coverage * 0.08) + exactRatio * 0.12)

        return ContinuationCandidate(
            period: period,
            pitchDelta: pitchDelta,
            strategy: pitchDelta == 0 ? .matchedCycle : .transposedCycle,
            confidence: confidence,
            score: score
        )
    }

    private static func compare<T: Equatable>(
        _ lhs: T?,
        _ rhs: T?,
        matches: inout Int,
        total: inout Int
    ) {
        guard lhs != nil || rhs != nil else { return }
        total += 1
        if lhs == rhs {
            matches += 1
        }
    }

    private static func transposed(_ cell: PatternCell, by semitones: Int) throws -> PatternCell {
        guard semitones != 0, let note = cell.note else { return cell }
        let midiNote = note.midiNote + semitones
        guard let transposedNote = Note(midiNote: midiNote) else {
            throw PatternContinuationToolError.noteOutOfRange(midiNote: midiNote)
        }
        var replacement = cell
        replacement.note = transposedNote
        // A transposed continuation is a native note, not the original
        // importer's exact tuning. Let the note derive its own playback period.
        replacement.amigaPeriod = nil
        return replacement
    }

    private static func pattern(forOrder order: Int, in song: PaulincheSong) -> Pattern? {
        guard song.orders.indices.contains(order) else { return nil }
        let patternID = song.orders[order].patternID
        return song.patterns.first { $0.id == patternID }
    }
}

private struct ContinuationCandidate {
    var period: Int
    var pitchDelta: Int
    var strategy: PatternContinuationStrategy
    var confidence: Double
    var score: Double
}

private struct ContinuationHistoryRow {
    var cell: PatternCell
    var effectiveInstrument: Int?
    var droppedUnsafeEffect: Bool

    var hasContinuableContent: Bool {
        !cell.isEmpty
    }
}

private struct ContinuationChannelState {
    var instrument: Int?
    var vibratoSpeed: UInt8 = 0
    var vibratoDepth: UInt8 = 0
    var tremoloSpeed: UInt8 = 0
    var tremoloDepth: UInt8 = 0
    var sampleOffset: EffectCommand?

    mutating func normalized(_ original: PatternCell) -> ContinuationHistoryRow {
        if let explicitInstrument = original.instrument {
            instrument = explicitInstrument
        }

        var cell = original
        let originalEffect = original.effect
        cell.effect = normalizedEffect(originalEffect)
        return ContinuationHistoryRow(
            cell: cell,
            effectiveInstrument: instrument,
            droppedUnsafeEffect: originalEffect != nil && cell.effect == nil
        )
    }

    private mutating func normalizedEffect(_ effect: EffectCommand?) -> EffectCommand? {
        guard let effect else { return nil }
        switch effect.code.uppercased() {
            case "0", "C":
                return effect
            case "4":
                let parameter = Self.resolvedModulationParameter(
                    effect.argument,
                    speed: &vibratoSpeed,
                    depth: &vibratoDepth
                )
                return EffectCommand(code: "4", argument: parameter)
            case "7":
                let parameter = Self.resolvedModulationParameter(
                    effect.argument,
                    speed: &tremoloSpeed,
                    depth: &tremoloDepth
                )
                return EffectCommand(code: "7", argument: parameter)
            case "9":
                if effect.argument > 0 || effect.exactSampleOffsetFrame != nil {
                    sampleOffset = effect
                    return effect
                }
                return sampleOffset
            case "E":
                let command = effect.argument >> 4
                return [0x09, 0x0C, 0x0D].contains(command) ? effect : nil
            default:
                return nil
        }
    }

    private static func resolvedModulationParameter(
        _ parameter: UInt8,
        speed: inout UInt8,
        depth: inout UInt8
    ) -> UInt8 {
        let requestedSpeed = parameter >> 4
        let requestedDepth = parameter & 0x0F
        if requestedSpeed > 0 {
            speed = requestedSpeed
        }
        if requestedDepth > 0 {
            depth = requestedDepth
        }
        return (speed << 4) | depth
    }
}
