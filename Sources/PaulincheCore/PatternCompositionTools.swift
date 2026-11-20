import Foundation

/// A concrete place in the played arrangement, including an order repeat.
/// Pattern IDs alone are not sufficient because one pattern can occur several
/// times in the arrangement and one order can itself repeat.
public struct PatternTimelineLocation: Equatable, Sendable {
    public var order: Int
    public var orderIteration: Int
    public var row: Int
    public var channel: Int
    public var patternID: Pattern.ID

    public init(order: Int, orderIteration: Int = 0, row: Int, channel: Int, patternID: Pattern.ID) {
        self.order = max(0, order)
        self.orderIteration = max(0, orderIteration)
        self.row = max(0, row)
        self.channel = max(0, channel)
        self.patternID = patternID
    }
}

public struct PatternTimelineNote: Equatable, Sendable {
    public var location: PatternTimelineLocation
    public var note: Note
    public var cell: PatternCell

    public init(location: PatternTimelineLocation, note: Note, cell: PatternCell) {
        self.location = location
        self.note = note
        self.cell = cell
    }
}

public enum PatternArpeggioChord: String, CaseIterable, Equatable, Sendable {
    case major
    case minor
    case suspendedSecond
    case suspendedFourth
    case diminished
    case augmented

    public var effectArgument: UInt8 {
        switch self {
            case .major: 0x47
            case .minor: 0x37
            case .suspendedSecond: 0x27
            case .suspendedFourth: 0x57
            case .diminished: 0x36
            case .augmented: 0x48
        }
    }
}

public enum PatternGlideArrival: String, CaseIterable, Equatable, Sendable {
    case legato
    case retrigger
    /// No glide at all: the destination note lands on its row through `L00`.
    case tie
}

public enum PatternGateRate: Int, CaseIterable, Equatable, Sendable {
    case row = 1
    case double = 2
    case triple = 3
    case quadruple = 4

    public var multiplier: Int { rawValue }
}

public struct PatternGatePattern: Equatable, Sendable {
    public var steps: [Bool]
    public var openVolume: UInt8
    public var rate: PatternGateRate

    public init(
        steps: [Bool],
        openVolume: UInt8 = 64,
        rate: PatternGateRate = .row
    ) {
        self.steps = steps.isEmpty ? [true] : Array(steps.prefix(16))
        self.openVolume = min(openVolume, 64)
        self.rate = rate
    }
}

public enum PatternDelayTiming: String, CaseIterable, Equatable, Sendable {
    case sixteenth
    case dottedSixteenth
    case eighthTriplet
    case eighth
    case dottedEighth
    case quarterTriplet
    case quarter

    /// Paulinche's pattern grid has four rows per quarter note. Keeping the
    /// interval rational avoids cumulative drift for triplets and dotted 1/16s.
    public func rowOffset(forRepeat repeatIndex: Int) -> Int {
        let (numerator, denominator): (Int, Int) = switch self {
            case .sixteenth: (1, 1)
            case .dottedSixteenth: (3, 2)
            case .eighthTriplet: (4, 3)
            case .eighth: (2, 1)
            case .dottedEighth: (3, 1)
            case .quarterTriplet: (8, 3)
            case .quarter: (4, 1)
        }
        let scaled = max(1, repeatIndex) * numerator
        return max(1, (scaled + denominator / 2) / denominator)
    }
}

public struct PatternDelaySettings: Equatable, Sendable {
    public var timing: PatternDelayTiming
    public var repeatCount: Int
    public var feedbackPercent: Int

    public init(
        timing: PatternDelayTiming = .eighth,
        repeatCount: Int = 3,
        feedbackPercent: Int = 65
    ) {
        self.timing = timing
        self.repeatCount = min(16, max(1, repeatCount))
        self.feedbackPercent = min(99, max(1, feedbackPercent))
    }
}

public struct PatternDelayReport: Equatable, Sendable {
    public var sourceCount: Int
    public var insertedCount: Int
    public var occupiedCount: Int
    public var clippedCount: Int

    public init(sourceCount: Int, insertedCount: Int, occupiedCount: Int, clippedCount: Int) {
        self.sourceCount = sourceCount
        self.insertedCount = insertedCount
        self.occupiedCount = occupiedCount
        self.clippedCount = clippedCount
    }
}

public enum PatternCompositionScope: Equatable, Sendable {
    case toNextNote
    case selectedRows(Range<Int>)
}

public enum PatternCompositionRecipe: Equatable, Sendable {
    case crescendo
    case glideToNextNote(arrival: PatternGlideArrival)
    case convertSelectionToLegato(arrival: PatternGlideArrival)
    case arpeggioToNextNote(PatternArpeggioChord)
    case vibratoToNextNote(parameter: UInt8)
    case tremoloToNextNote(parameter: UInt8)
    case rhythmicGate(PatternGatePattern)
    case insertDelay(PatternDelaySettings)
    case nativeNoteOff(decrescendo: Bool)

    public var supportsRowSelection: Bool {
        switch self {
            case .glideToNextNote: false
            case .crescendo,
                 .convertSelectionToLegato,
                 .arpeggioToNextNote,
                 .vibratoToNextNote,
                 .tremoloToNextNote,
                 .rhythmicGate,
                 .insertDelay,
                 .nativeNoteOff:
                true
        }
    }
}

public struct PatternCompositionCellEdit: Equatable, Sendable {
    public var patternID: Pattern.ID
    public var row: Int
    public var channel: Int
    public var originalCell: PatternCell
    public var replacementCell: PatternCell

    public init(
        patternID: Pattern.ID,
        row: Int,
        channel: Int,
        originalCell: PatternCell,
        replacementCell: PatternCell
    ) {
        self.patternID = patternID
        self.row = row
        self.channel = channel
        self.originalCell = originalCell
        self.replacementCell = replacementCell
    }
}

public struct PatternCompositionPlan: Equatable, Sendable {
    public var recipe: PatternCompositionRecipe
    public var scope: PatternCompositionScope
    public var source: PatternTimelineNote
    public var destination: PatternTimelineNote?
    public var edits: [PatternCompositionCellEdit]
    public var glideSpeed: UInt8?
    public var glideCount: Int?
    public var delayReport: PatternDelayReport?

    public init(
        recipe: PatternCompositionRecipe,
        scope: PatternCompositionScope,
        source: PatternTimelineNote,
        destination: PatternTimelineNote?,
        edits: [PatternCompositionCellEdit],
        glideSpeed: UInt8? = nil,
        glideCount: Int? = nil,
        delayReport: PatternDelayReport? = nil
    ) {
        self.recipe = recipe
        self.scope = scope
        self.source = source
        self.destination = destination
        self.edits = edits
        self.glideSpeed = glideSpeed
        self.glideCount = glideCount
        self.delayReport = delayReport
    }
}

public enum PatternCompositionToolError: Error, Equatable, Sendable {
    case invalidSource
    case sourceHasNoNote
    case previousGlideNoteNotFound
    case previousGateNoteNotFound
    case previousNoteOffNoteNotFound
    case nextNoteNotFound
    case nextNoteRequiresArrangementDecision(PatternTimelineLocation)
    case selectionEndHasNoNote(row: Int, channel: Int)
    case invalidRowSelection
    case insufficientRows
    case occupiedNote(row: Int, channel: Int)
    case occupiedInstrument(row: Int, channel: Int)
    case occupiedEffect(row: Int, channel: Int)
    case occupiedVolume(row: Int, channel: Int)
    case glideTooSteep(requiredSpeed: Int)
    case selectionNeedsMultipleNotes
    case selectionHasNoNotes
    case retriggerGlideNeedsGap(row: Int, channel: Int)
}

public enum PatternCompositionEffectConflictPolicy: Equatable, Sendable {
    case reject
    case replaceMatchingCommand
    case replaceAll
}

public enum PatternCompositionTools {
    /// Searches the played arrangement rather than merely scanning the current
    /// pattern. Callers can therefore distinguish "no next note" from a note
    /// that exists beyond the current editable occurrence.
    public static func nextNote(
        in song: PaulincheSong,
        after source: PatternTimelineLocation
    ) -> PatternTimelineNote? {
        guard song.orders.indices.contains(source.order),
              source.orderIteration < song.repeatCount(forOrder: source.order)
        else { return nil }

        for order in source.order..<song.orders.count {
            guard let pattern = pattern(forOrder: order, in: song) else { continue }
            let firstIteration = order == source.order ? source.orderIteration : 0
            let iterationCount = song.repeatCount(forOrder: order)
            guard firstIteration < iterationCount else { continue }

            for iteration in firstIteration..<iterationCount {
                let firstRow = order == source.order && iteration == source.orderIteration
                    ? source.row + 1
                    : 0
                guard firstRow < pattern.rows.count else { continue }

                for row in firstRow..<pattern.rows.count {
                    guard pattern.rows[row].cells.indices.contains(source.channel) else { continue }
                    let cell = pattern.rows[row].cells[source.channel]
                    guard let note = cell.note else { continue }
                    return PatternTimelineNote(
                        location: PatternTimelineLocation(
                            order: order,
                            orderIteration: iteration,
                            row: row,
                            channel: source.channel,
                            patternID: pattern.id
                        ),
                        note: note,
                        cell: cell
                    )
                }
            }
        }
        return nil
    }

    public static func planLegatoSelection(
        arrival: PatternGlideArrival,
        in song: PaulincheSong,
        at order: Int,
        selection: PatternEventSelection,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy = .reject
    ) throws -> PatternCompositionPlan {
        guard song.orders.indices.contains(order),
              let patternIndex = song.patterns.firstIndex(where: {
                  $0.id == song.orders[order].patternID
              })
        else { throw PatternCompositionToolError.invalidSource }

        let pattern = song.patterns[patternIndex]
        guard let selection = selection.normalized(
            rowCount: pattern.rows.count,
            channelCount: song.channelCount
        ),
              let selectedRows = selection.rowRange(rowCount: pattern.rows.count)
        else { throw PatternCompositionToolError.invalidRowSelection }

        let channels = selection.channelScope.channelRange(channelCount: song.channelCount)
        let recipe = PatternCompositionRecipe.convertSelectionToLegato(arrival: arrival)
        var firstNote: PatternTimelineNote?
        var lastNote: PatternTimelineNote?
        var edits: [PatternCompositionCellEdit] = []
        var glideCount = 0

        for channel in channels {
            let notes = selectedRows.compactMap { row -> PatternTimelineNote? in
                let cell = pattern.rows[row].cells[channel]
                guard let note = cell.note else { return nil }
                return PatternTimelineNote(
                    location: PatternTimelineLocation(
                        order: order,
                        row: row,
                        channel: channel,
                        patternID: pattern.id
                    ),
                    note: note,
                    cell: cell
                )
            }
            guard notes.count > 1 else { continue }
            firstNote = firstNote ?? notes[0]
            lastNote = notes[notes.count - 1]

            if arrival == .tie {
                for destination in notes.dropFirst() {
                    let row = destination.location.row
                    let original = pattern.rows[row].cells[channel]
                    var replacement = original
                    try replaceEffect(in: &replacement, with: .legato(), row: row, channel: channel, policy: effectConflictPolicy)
                    if replacement != original {
                        edits.append(PatternCompositionCellEdit(
                            patternID: pattern.id, row: row, channel: channel,
                            originalCell: original, replacementCell: replacement
                        ))
                    }
                    glideCount += 1
                }
                continue
            }

            for pairIndex in 1..<notes.count {
                let source = notes[pairIndex - 1]
                let destination = notes[pairIndex]
                let glideRow: Int
                switch arrival {
                    case .legato, .tie:
                        glideRow = destination.location.row
                    case .retrigger:
                        glideRow = destination.location.row - 1
                        guard glideRow > source.location.row else {
                            throw PatternCompositionToolError.retriggerGlideNeedsGap(
                                row: destination.location.row,
                                channel: channel
                            )
                        }
                }

                let exactRate = try oneRowGlideRate(
                    song: song,
                    source: source,
                    destination: destination,
                    glideRow: glideRow
                )
                let original = pattern.rows[glideRow].cells[channel]
                var replacement = original
                let desiredEffect = EffectCommand.preciseTonePortamento(
                    rate: exactRate,
                    continuePreviousRate: false
                )
                try replaceEffect(
                    in: &replacement,
                    with: desiredEffect,
                    row: glideRow,
                    channel: channel,
                    policy: effectConflictPolicy
                )

                if arrival == .retrigger {
                    replacement.note = destination.note
                    replacement.amigaPeriod = destination.cell.amigaPeriod ?? destination.note.amigaPeriod
                }
                if replacement != original {
                    edits.append(PatternCompositionCellEdit(
                        patternID: pattern.id,
                        row: glideRow,
                        channel: channel,
                        originalCell: original,
                        replacementCell: replacement
                    ))
                }

                if arrival == .retrigger {
                    let destinationOriginal = pattern.rows[destination.location.row].cells[channel]
                    if let destinationEffect = destinationOriginal.effect,
                       isTonePortamento(destinationEffect)
                    {
                        switch effectConflictPolicy {
                            case .reject:
                                throw PatternCompositionToolError.occupiedEffect(
                                    row: destination.location.row,
                                    channel: channel
                                )
                            case .replaceMatchingCommand:
                                guard isPlainTonePortamento(destinationEffect) else {
                                    throw PatternCompositionToolError.occupiedEffect(
                                        row: destination.location.row,
                                        channel: channel
                                    )
                                }
                            case .replaceAll:
                                break
                        }
                        var destinationReplacement = destinationOriginal
                        destinationReplacement.effect = nil
                        edits.append(PatternCompositionCellEdit(
                            patternID: pattern.id,
                            row: destination.location.row,
                            channel: channel,
                            originalCell: destinationOriginal,
                            replacementCell: destinationReplacement
                        ))
                    }
                }
                glideCount += 1
            }
        }

        guard let source = firstNote, let destination = lastNote, glideCount > 0 else {
            throw PatternCompositionToolError.selectionNeedsMultipleNotes
        }
        return PatternCompositionPlan(
            recipe: recipe,
            scope: .selectedRows(selectedRows),
            source: source,
            destination: destination,
            edits: edits,
            glideCount: glideCount
        )
    }

    public static func planNativeNoteOffSelection(
        decrescendo: Bool,
        in song: PaulincheSong,
        at order: Int,
        selection: PatternEventSelection,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy = .reject
    ) throws -> PatternCompositionPlan {
        guard song.orders.indices.contains(order),
              let patternIndex = song.patterns.firstIndex(where: {
                  $0.id == song.orders[order].patternID
              })
        else { throw PatternCompositionToolError.invalidSource }

        let pattern = song.patterns[patternIndex]
        guard let selection = selection.normalized(
            rowCount: pattern.rows.count,
            channelCount: song.channelCount
        ),
              let selectedRows = selection.rowRange(rowCount: pattern.rows.count)
        else { throw PatternCompositionToolError.invalidRowSelection }

        let recipe = PatternCompositionRecipe.nativeNoteOff(decrescendo: decrescendo)
        let channels = selection.channelScope.channelRange(channelCount: song.channelCount)
        var firstSource: PatternTimelineNote?
        var edits: [PatternCompositionCellEdit] = []

        for channel in channels {
            let sourceLocation = PatternTimelineLocation(
                order: order,
                row: selectedRows.lowerBound,
                channel: channel,
                patternID: pattern.id
            )
            do {
                let channelPlan = try plan(
                    recipe,
                    in: song,
                    from: sourceLocation,
                    scope: .selectedRows(selectedRows),
                    effectConflictPolicy: effectConflictPolicy
                )
                firstSource = firstSource ?? channelPlan.source
                edits.append(contentsOf: channelPlan.edits)
            } catch PatternCompositionToolError.previousNoteOffNoteNotFound {
                continue
            }
        }

        guard let source = firstSource else {
            throw PatternCompositionToolError.previousNoteOffNoteNotFound
        }
        return PatternCompositionPlan(
            recipe: recipe,
            scope: .selectedRows(selectedRows),
            source: source,
            destination: nil,
            edits: edits
        )
    }

    public static func planDelay(
        _ settings: PatternDelaySettings,
        in song: PaulincheSong,
        from sourceLocation: PatternTimelineLocation,
        selection: PatternEventSelection? = nil
    ) throws -> PatternCompositionPlan {
        let settings = PatternDelaySettings(
            timing: settings.timing,
            repeatCount: settings.repeatCount,
            feedbackPercent: settings.feedbackPercent
        )
        guard song.orders.indices.contains(sourceLocation.order),
              sourceLocation.orderIteration < song.repeatCount(forOrder: sourceLocation.order),
              song.orders[sourceLocation.order].patternID == sourceLocation.patternID,
              let patternIndex = song.patterns.firstIndex(where: { $0.id == sourceLocation.patternID })
        else { throw PatternCompositionToolError.invalidSource }

        let pattern = song.patterns[patternIndex]
        guard pattern.rows.indices.contains(sourceLocation.row),
              pattern.rows[sourceLocation.row].cells.indices.contains(sourceLocation.channel)
        else { throw PatternCompositionToolError.invalidSource }

        let normalizedSelection = selection?.normalized(
            rowCount: pattern.rows.count,
            channelCount: song.channelCount
        )
        if selection != nil, normalizedSelection == nil {
            throw PatternCompositionToolError.invalidRowSelection
        }
        if let normalizedSelection,
           !normalizedSelection.contains(
               row: sourceLocation.row,
               channel: sourceLocation.channel,
               rowCount: pattern.rows.count,
               channelCount: song.channelCount
           )
        {
            throw PatternCompositionToolError.invalidRowSelection
        }

        let sourceRows: Range<Int>
        let sourceChannels: ClosedRange<Int>
        let scope: PatternCompositionScope
        if let normalizedSelection,
           let rows = normalizedSelection.rowRange(rowCount: pattern.rows.count)
        {
            sourceRows = rows
            sourceChannels = normalizedSelection.channelScope.channelRange(channelCount: song.channelCount)
            scope = .selectedRows(rows)
        } else {
            sourceRows = sourceLocation.row..<(sourceLocation.row + 1)
            sourceChannels = sourceLocation.channel...sourceLocation.channel
            scope = .toNextNote
        }

        var sources: [PatternTimelineNote] = []
        for row in sourceRows {
            for channel in sourceChannels {
                let cell = pattern.rows[row].cells[channel]
                guard let note = cell.note else { continue }
                sources.append(PatternTimelineNote(
                    location: PatternTimelineLocation(
                        order: sourceLocation.order,
                        orderIteration: sourceLocation.orderIteration,
                        row: row,
                        channel: channel,
                        patternID: pattern.id
                    ),
                    note: note,
                    cell: cell
                ))
            }
        }
        guard let firstSource = sources.first else {
            if normalizedSelection != nil {
                throw PatternCompositionToolError.selectionHasNoNotes
            }
            throw PatternCompositionToolError.sourceHasNoNote
        }

        let recipe = PatternCompositionRecipe.insertDelay(settings)
        var edits: [PatternCompositionCellEdit] = []
        var reservedTargets = Set<Int>()
        var occupiedCount = 0
        var clippedCount = 0

        for source in sources {
            let channel = source.location.channel
            let sourceVolume = effectiveVolume(
                in: song,
                patternIndex: patternIndex,
                channel: channel,
                throughRow: source.location.row
            )
            let instrumentReference = effectiveInstrumentReference(
                in: song,
                patternIndex: patternIndex,
                channel: channel,
                throughRow: source.location.row
            )
            for repeatIndex in 1...settings.repeatCount {
                let targetRow = source.location.row + settings.timing.rowOffset(forRepeat: repeatIndex)
                guard pattern.rows.indices.contains(targetRow) else {
                    clippedCount += 1
                    continue
                }
                let targetKey = targetRow * song.channelCount + channel
                let original = pattern.rows[targetRow].cells[channel]
                guard original.isEmpty, !reservedTargets.contains(targetKey) else {
                    occupiedCount += 1
                    continue
                }

                let feedback = Double(settings.feedbackPercent) / 100.0
                let fadedVolume = UInt8(min(64, max(
                    1,
                    Int((Double(sourceVolume) * pow(feedback, Double(repeatIndex))).rounded())
                )))
                let replacement = PatternCell(
                    note: source.note,
                    instrument: instrumentReference,
                    volume: fadedVolume,
                    amigaPeriod: source.cell.amigaPeriod ?? source.note.amigaPeriod
                )
                edits.append(PatternCompositionCellEdit(
                    patternID: pattern.id,
                    row: targetRow,
                    channel: channel,
                    originalCell: original,
                    replacementCell: replacement
                ))
                reservedTargets.insert(targetKey)
            }
        }

        return PatternCompositionPlan(
            recipe: recipe,
            scope: scope,
            source: firstSource,
            destination: nil,
            edits: edits,
            delayReport: PatternDelayReport(
                sourceCount: sources.count,
                insertedCount: edits.count,
                occupiedCount: occupiedCount,
                clippedCount: clippedCount
            )
        )
    }

    public static func plan(
        _ recipe: PatternCompositionRecipe,
        in song: PaulincheSong,
        from sourceLocation: PatternTimelineLocation,
        scope: PatternCompositionScope = .toNextNote,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy = .reject
    ) throws -> PatternCompositionPlan {
        guard song.orders.indices.contains(sourceLocation.order),
              sourceLocation.orderIteration < song.repeatCount(forOrder: sourceLocation.order),
              song.orders[sourceLocation.order].patternID == sourceLocation.patternID,
              let patternIndex = song.patterns.firstIndex(where: { $0.id == sourceLocation.patternID }),
              song.patterns[patternIndex].rows.indices.contains(sourceLocation.row),
              song.patterns[patternIndex].rows[sourceLocation.row].cells.indices.contains(sourceLocation.channel)
        else { throw PatternCompositionToolError.invalidSource }

        if case .crescendo = recipe {
            return try crescendoPlan(
                recipe: recipe,
                scope: scope,
                patternIndex: patternIndex,
                sourceLocation: sourceLocation,
                song: song,
                effectConflictPolicy: effectConflictPolicy
            )
        }
        if case .convertSelectionToLegato = recipe {
            throw PatternCompositionToolError.invalidRowSelection
        }
        if case let .insertDelay(settings) = recipe {
            return try planDelay(settings, in: song, from: sourceLocation)
        }

        let recipeSourceLocation: PatternTimelineLocation
        if (recipe.isRhythmicGate || recipe.isNativeNoteOff),
           case let .selectedRows(rows) = scope
        {
            let pattern = song.patterns[patternIndex]
            guard rows.lowerBound >= 0,
                  rows.upperBound <= pattern.rows.count,
                  !rows.isEmpty,
                  rows.contains(sourceLocation.row)
            else { throw PatternCompositionToolError.invalidRowSelection }
            recipeSourceLocation = PatternTimelineLocation(
                order: sourceLocation.order,
                orderIteration: sourceLocation.orderIteration,
                row: rows.lowerBound,
                channel: sourceLocation.channel,
                patternID: sourceLocation.patternID
            )
        } else {
            recipeSourceLocation = sourceLocation
        }

        let sourceCell = song.patterns[patternIndex]
            .rows[recipeSourceLocation.row]
            .cells[recipeSourceLocation.channel]
        let sourceNote: PatternTimelineNote
        let startsGlideOnSourceRow: Bool
        if let sourceNoteValue = sourceCell.note {
            sourceNote = PatternTimelineNote(
                location: recipeSourceLocation,
                note: sourceNoteValue,
                cell: sourceCell
            )
            startsGlideOnSourceRow = false
        } else if case .glideToNextNote = recipe {
            guard let previousNote = previousNote(in: song, before: recipeSourceLocation) else {
                throw PatternCompositionToolError.previousGlideNoteNotFound
            }
            sourceNote = previousNote
            startsGlideOnSourceRow = true
        } else if case .rhythmicGate = recipe,
                  case .selectedRows = scope
        {
            guard let previousNote = previousNote(in: song, before: recipeSourceLocation) else {
                throw PatternCompositionToolError.previousGateNoteNotFound
            }
            sourceNote = previousNote
            startsGlideOnSourceRow = false
        } else if case .nativeNoteOff = recipe {
            guard let previousNote = previousNote(in: song, before: recipeSourceLocation) else {
                throw PatternCompositionToolError.previousNoteOffNoteNotFound
            }
            sourceNote = previousNote
            startsGlideOnSourceRow = false
        } else {
            throw PatternCompositionToolError.sourceHasNoNote
        }

        switch recipe {
            case .crescendo:
                throw PatternCompositionToolError.invalidSource
            case let .glideToNextNote(arrival):
                let destination = try nextEditableDestination(in: song, after: sourceLocation)
                return try glidePlan(
                    recipe: recipe,
                    arrival: arrival,
                    song: song,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    destination: destination,
                    firstGlideRow: startsGlideOnSourceRow
                        ? sourceLocation.row
                        : sourceLocation.row + 1
                )
            case .convertSelectionToLegato:
                throw PatternCompositionToolError.invalidRowSelection
            case let .arpeggioToNextNote(chord):
                let span = try effectSpan(
                    scope: scope,
                    song: song,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    scopeAnchor: recipeSourceLocation
                )
                return try sustainedEffectPlan(
                    recipe: recipe,
                    effect: EffectCommand(code: "0", argument: chord.effectArgument),
                    scope: scope,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    rows: span.rows,
                    destination: span.destination,
                    song: song,
                    effectConflictPolicy: effectConflictPolicy
                )
            case let .vibratoToNextNote(parameter):
                let span = try effectSpan(
                    scope: scope,
                    song: song,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    scopeAnchor: recipeSourceLocation
                )
                return try sustainedEffectPlan(
                    recipe: recipe,
                    effect: EffectCommand(code: "4", argument: parameter),
                    scope: scope,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    rows: span.rows,
                    destination: span.destination,
                    song: song,
                    effectConflictPolicy: effectConflictPolicy
                )
            case let .tremoloToNextNote(parameter):
                let span = try effectSpan(
                    scope: scope,
                    song: song,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    scopeAnchor: recipeSourceLocation
                )
                return try sustainedEffectPlan(
                    recipe: recipe,
                    effect: EffectCommand(code: "7", argument: parameter),
                    scope: scope,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    rows: span.rows,
                    destination: span.destination,
                    song: song,
                    effectConflictPolicy: effectConflictPolicy
                )
            case let .rhythmicGate(pattern):
                let span = try effectSpan(
                    scope: scope,
                    song: song,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    scopeAnchor: recipeSourceLocation
                )
                return try rhythmicGatePlan(
                    recipe: recipe,
                    gatePattern: pattern,
                    scope: scope,
                    patternIndex: patternIndex,
                    source: sourceNote,
                    rows: span.rows,
                    destination: span.destination,
                    song: song,
                    effectConflictPolicy: effectConflictPolicy
                )
            case .insertDelay:
                throw PatternCompositionToolError.invalidSource
            case let .nativeNoteOff(decrescendo):
                return try nativeNoteOffPlan(
                    recipe: recipe,
                    decrescendo: decrescendo,
                    scope: scope,
                    patternIndex: patternIndex,
                    sourceLocation: sourceLocation,
                    source: sourceNote,
                    song: song,
                    effectConflictPolicy: effectConflictPolicy
                )
        }
    }

    @discardableResult
    public static func apply(_ plan: PatternCompositionPlan, to song: inout PaulincheSong) -> Bool {
        PatternCompositionEditApplier.apply(plan.edits, to: &song)
    }

    private static func crescendoPlan(
        recipe: PatternCompositionRecipe,
        scope: PatternCompositionScope,
        patternIndex: Int,
        sourceLocation: PatternTimelineLocation,
        song: PaulincheSong,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy
    ) throws -> PatternCompositionPlan {
        let pattern = song.patterns[patternIndex]
        let channel = sourceLocation.channel
        let rows: Range<Int>
        let destination: PatternTimelineNote

        switch scope {
            case .toNextNote:
                destination = try nextEditableDestination(in: song, after: sourceLocation)
                rows = sourceLocation.row..<(destination.location.row + 1)
            case let .selectedRows(selectedRows):
                guard selectedRows.lowerBound >= 0,
                      selectedRows.upperBound <= pattern.rows.count,
                      selectedRows.contains(sourceLocation.row)
                else { throw PatternCompositionToolError.invalidRowSelection }
                guard selectedRows.count > 1 else {
                    throw PatternCompositionToolError.insufficientRows
                }
                let destinationRow = selectedRows.upperBound - 1
                let destinationCell = pattern.rows[destinationRow].cells[channel]
                guard let destinationNote = destinationCell.note else {
                    throw PatternCompositionToolError.selectionEndHasNoNote(
                        row: destinationRow,
                        channel: channel
                    )
                }
                destination = PatternTimelineNote(
                    location: PatternTimelineLocation(
                        order: sourceLocation.order,
                        orderIteration: sourceLocation.orderIteration,
                        row: destinationRow,
                        channel: channel,
                        patternID: pattern.id
                    ),
                    note: destinationNote,
                    cell: destinationCell
                )
                rows = selectedRows
        }

        guard rows.count > 1 else {
            throw PatternCompositionToolError.insufficientRows
        }
        for row in rows.dropLast() {
            let cell = pattern.rows[row].cells[channel]
            if cell.note != nil {
                throw PatternCompositionToolError.occupiedNote(row: row, channel: channel)
            }
            if cell.instrument != nil {
                throw PatternCompositionToolError.occupiedInstrument(row: row, channel: channel)
            }
        }

        let targetVolume = effectiveVolume(
            in: song,
            patternIndex: patternIndex,
            channel: channel,
            throughRow: destination.location.row
        )
        let finalOffset = rows.count - 1
        var edits: [PatternCompositionCellEdit] = []

        for (offset, row) in rows.enumerated() {
            let original = pattern.rows[row].cells[channel]
            let desiredVolume = UInt8(
                min(64, max(0, Int(
                    (Double(targetVolume) * Double(offset) / Double(finalOffset)).rounded()
                )))
            )
            if let existingVolume = original.volume, existingVolume != desiredVolume {
                switch effectConflictPolicy {
                    case .reject, .replaceMatchingCommand:
                        throw PatternCompositionToolError.occupiedVolume(row: row, channel: channel)
                    case .replaceAll:
                        break
                }
            }

            var replacement = original
            replacement.volume = desiredVolume
            if row == rows.lowerBound {
                replacement.note = destination.note
                replacement.instrument = destination.cell.instrument
                replacement.amigaPeriod = destination.cell.amigaPeriod
            } else if row == destination.location.row {
                replacement.note = nil
                replacement.instrument = nil
                replacement.amigaPeriod = nil
            }
            guard replacement != original else { continue }
            edits.append(PatternCompositionCellEdit(
                patternID: pattern.id,
                row: row,
                channel: channel,
                originalCell: original,
                replacementCell: replacement
            ))
        }

        return PatternCompositionPlan(
            recipe: recipe,
            scope: scope,
            source: destination,
            destination: destination,
            edits: edits
        )
    }

    private static func glidePlan(
        recipe: PatternCompositionRecipe,
        arrival: PatternGlideArrival,
        song: PaulincheSong,
        patternIndex: Int,
        source: PatternTimelineNote,
        destination: PatternTimelineNote,
        firstGlideRow: Int
    ) throws -> PatternCompositionPlan {
        guard firstGlideRow < destination.location.row else {
            throw PatternCompositionToolError.insufficientRows
        }

        let glideRows = firstGlideRow..<destination.location.row
        let ticksByRow = glideRows.map { row in
            let streamIndex = rowStreamIndex(
                order: source.location.order,
                orderIteration: source.location.orderIteration,
                row: row,
                in: song
            )
            let ticks = PlaybackTiming.effectiveTicksPerRow(
                baseSpeed: song.speed,
                groove: song.groove,
                rowStreamIndex: streamIndex
            )
            return max(0, ticks - 1)
        }
        let availableTicks = ticksByRow.reduce(0, +)
        guard availableTicks > 0 else {
            throw PatternCompositionToolError.insufficientRows
        }

        let sourcePeriod = Int(source.cell.amigaPeriod ?? source.note.amigaPeriod)
        let destinationPeriod = Int(destination.cell.amigaPeriod ?? destination.note.amigaPeriod)
        let periodDistance = abs(destinationPeriod - sourcePeriod)
        let exactRate = Double(periodDistance) / Double(availableTicks)
        let requiredSpeed = max(1, Int(ceil(exactRate)))
        guard requiredSpeed <= 255 else {
            throw PatternCompositionToolError.glideTooSteep(requiredSpeed: requiredSpeed)
        }
        let pattern = song.patterns[patternIndex]
        var edits: [PatternCompositionCellEdit] = []

        for row in glideRows {
            let original = pattern.rows[row].cells[source.location.channel]
            guard original.effect == nil else {
                throw PatternCompositionToolError.occupiedEffect(row: row, channel: source.location.channel)
            }
            var replacement = original
            replacement.effect = .preciseTonePortamento(
                rate: exactRate,
                continuePreviousRate: row != firstGlideRow
            )
            if row == firstGlideRow {
                // A tone-portamento target note changes the destination without
                // retriggering the current voice. Continuation rows then keep
                // moving toward it until the original next note is reached.
                replacement.note = destination.note
                replacement.amigaPeriod = destination.cell.amigaPeriod ?? destination.note.amigaPeriod
            }
            edits.append(PatternCompositionCellEdit(
                patternID: pattern.id,
                row: row,
                channel: source.location.channel,
                originalCell: original,
                replacementCell: replacement
            ))
        }

        let destinationOriginal = pattern.rows[destination.location.row].cells[source.location.channel]
        switch arrival {
            case .tie:
                throw PatternCompositionToolError.invalidSource
            case .legato:
                if let effect = destinationOriginal.effect {
                    guard isTonePortamento(effect) else {
                        throw PatternCompositionToolError.occupiedEffect(
                            row: destination.location.row,
                            channel: source.location.channel
                        )
                    }
                } else {
                    var destinationReplacement = destinationOriginal
                    destinationReplacement.effect = .preciseTonePortamento(
                        rate: exactRate,
                        continuePreviousRate: true
                    )
                    edits.append(PatternCompositionCellEdit(
                        patternID: pattern.id,
                        row: destination.location.row,
                        channel: source.location.channel,
                        originalCell: destinationOriginal,
                        replacementCell: destinationReplacement
                    ))
                }
            case .retrigger:
                if let effect = destinationOriginal.effect, isTonePortamento(effect) {
                    throw PatternCompositionToolError.occupiedEffect(
                        row: destination.location.row,
                        channel: source.location.channel
                    )
                }
        }

        return PatternCompositionPlan(
            recipe: recipe,
            scope: .toNextNote,
            source: source,
            destination: destination,
            edits: edits,
            glideSpeed: UInt8(requiredSpeed)
        )
    }

    private static func sustainedEffectPlan(
        recipe: PatternCompositionRecipe,
        effect: EffectCommand,
        scope: PatternCompositionScope,
        patternIndex: Int,
        source: PatternTimelineNote,
        rows: Range<Int>,
        destination: PatternTimelineNote?,
        song: PaulincheSong,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy
    ) throws -> PatternCompositionPlan {
        let pattern = song.patterns[patternIndex]
        var edits: [PatternCompositionCellEdit] = []

        for row in rows {
            let original = pattern.rows[row].cells[source.location.channel]
            if original.effect == effect {
                continue
            }
            if let existingEffect = original.effect {
                switch effectConflictPolicy {
                    case .reject:
                        throw PatternCompositionToolError.occupiedEffect(row: row, channel: source.location.channel)
                    case .replaceMatchingCommand:
                        guard existingEffect.code == effect.code else {
                            throw PatternCompositionToolError.occupiedEffect(row: row, channel: source.location.channel)
                        }
                    case .replaceAll:
                        break
                }
            }
            var replacement = original
            replacement.effect = effect
            edits.append(PatternCompositionCellEdit(
                patternID: pattern.id,
                row: row,
                channel: source.location.channel,
                originalCell: original,
                replacementCell: replacement
            ))
        }

        return PatternCompositionPlan(
            recipe: recipe,
            scope: scope,
            source: source,
            destination: destination,
            edits: edits
        )
    }

    private static func rhythmicGatePlan(
        recipe: PatternCompositionRecipe,
        gatePattern: PatternGatePattern,
        scope: PatternCompositionScope,
        patternIndex: Int,
        source: PatternTimelineNote,
        rows: Range<Int>,
        destination: PatternTimelineNote?,
        song: PaulincheSong,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy
    ) throws -> PatternCompositionPlan {
        let pattern = song.patterns[patternIndex]
        var edits: [PatternCompositionCellEdit] = []
        let multiplier = gatePattern.rate.multiplier

        for (offset, row) in rows.enumerated() {
            let original = pattern.rows[row].cells[source.location.channel]
            let desiredVolume: UInt8
            let desiredEffect: EffectCommand?
            if multiplier == 1 {
                let isOpen = gatePattern.steps[offset % gatePattern.steps.count]
                desiredVolume = isOpen ? gatePattern.openVolume : 0
                desiredEffect = nil
            } else {
                var gateMask = UInt8(0)
                for substep in 0..<multiplier {
                    let patternIndex = (offset * multiplier + substep) % gatePattern.steps.count
                    if gatePattern.steps[patternIndex] {
                        gateMask |= UInt8(1 << substep)
                    }
                }
                desiredVolume = gatePattern.openVolume
                desiredEffect = .rhythmicGate(multiplier: multiplier, mask: gateMask)
            }

            if let existingVolume = original.volume {
                guard existingVolume == desiredVolume || effectConflictPolicy == .replaceAll else {
                    throw PatternCompositionToolError.occupiedVolume(row: row, channel: source.location.channel)
                }
            }

            if let desiredEffect,
               original.effect != desiredEffect,
               let existingEffect = original.effect
            {
                switch effectConflictPolicy {
                    case .reject:
                        throw PatternCompositionToolError.occupiedEffect(row: row, channel: source.location.channel)
                    case .replaceMatchingCommand:
                        guard existingEffect.code == desiredEffect.code else {
                            throw PatternCompositionToolError.occupiedEffect(row: row, channel: source.location.channel)
                        }
                    case .replaceAll:
                        break
                }
            }

            var replacement = original
            replacement.volume = desiredVolume
            if let desiredEffect {
                replacement.effect = desiredEffect
            } else if replacement.effect?.code.uppercased() == EffectCommand.rhythmicGateCode {
                replacement.effect = nil
            }
            guard replacement != original else { continue }
            edits.append(PatternCompositionCellEdit(
                patternID: pattern.id,
                row: row,
                channel: source.location.channel,
                originalCell: original,
                replacementCell: replacement
            ))
        }

        if case .selectedRows = scope,
           gatePattern.steps[(rows.count * multiplier - 1) % gatePattern.steps.count] == false,
           pattern.rows.indices.contains(rows.upperBound) {
            let restoreRow = rows.upperBound
            let original = pattern.rows[restoreRow].cells[source.location.channel]
            if original.note == nil, original.volume == nil {
                var replacement = original
                replacement.volume = gatePattern.openVolume
                edits.append(PatternCompositionCellEdit(
                    patternID: pattern.id,
                    row: restoreRow,
                    channel: source.location.channel,
                    originalCell: original,
                    replacementCell: replacement
                ))
            }
        }

        return PatternCompositionPlan(
            recipe: recipe,
            scope: scope,
            source: source,
            destination: destination,
            edits: edits
        )
    }

    private static func nativeNoteOffPlan(
        recipe: PatternCompositionRecipe,
        decrescendo: Bool,
        scope: PatternCompositionScope,
        patternIndex: Int,
        sourceLocation: PatternTimelineLocation,
        source: PatternTimelineNote,
        song: PaulincheSong,
        effectConflictPolicy: PatternCompositionEffectConflictPolicy
    ) throws -> PatternCompositionPlan {
        let pattern = song.patterns[patternIndex]
        let rows: Range<Int>
        switch scope {
            case .toNextNote:
                rows = sourceLocation.row..<(sourceLocation.row + 1)
            case let .selectedRows(selectedRows):
                guard selectedRows.lowerBound >= 0,
                      selectedRows.upperBound <= pattern.rows.count,
                      !selectedRows.isEmpty,
                      selectedRows.contains(sourceLocation.row)
                else { throw PatternCompositionToolError.invalidRowSelection }
                rows = selectedRows
        }

        let channel = sourceLocation.channel
        let noteOffRow = rows.upperBound - 1
        let instrument = effectiveInstrument(
            in: song,
            patternIndex: patternIndex,
            channel: channel,
            throughRow: noteOffRow
        )
        let noteOff = EffectCommand.nativeNoteOff(
            releaseSeconds: nativeReleaseSeconds(for: instrument)
        )
        var replacements: [Int: PatternCell] = [:]

        if decrescendo, rows.count > 1 {
            let rampRows = rows.lowerBound..<noteOffRow
            let startVolume = effectiveVolume(
                in: song,
                patternIndex: patternIndex,
                channel: channel,
                throughRow: rows.lowerBound
            )
            let rampCount = rampRows.count
            for (offset, row) in rampRows.enumerated() {
                var replacement = pattern.rows[row].cells[channel]
                let remaining = rampCount - offset
                replacement.volume = UInt8(
                    min(64, max(0, Int((Double(startVolume) * Double(remaining) / Double(rampCount + 1)).rounded())))
                )
                replacements[row] = replacement
            }
        }

        let noteOffOriginal = pattern.rows[noteOffRow].cells[channel]
        if let existingEffect = noteOffOriginal.effect, existingEffect != noteOff {
            switch effectConflictPolicy {
                case .reject:
                    throw PatternCompositionToolError.occupiedEffect(row: noteOffRow, channel: channel)
                case .replaceMatchingCommand:
                    guard existingEffect.code.uppercased() == EffectCommand.nativeNoteOffCode else {
                        throw PatternCompositionToolError.occupiedEffect(row: noteOffRow, channel: channel)
                    }
                case .replaceAll:
                    break
            }
        }
        var noteOffReplacement = replacements[noteOffRow] ?? noteOffOriginal
        noteOffReplacement.effect = noteOff
        replacements[noteOffRow] = noteOffReplacement

        let edits = replacements.keys.sorted().compactMap { row -> PatternCompositionCellEdit? in
            let original = pattern.rows[row].cells[channel]
            guard let replacement = replacements[row], replacement != original else { return nil }
            return PatternCompositionCellEdit(
                patternID: pattern.id,
                row: row,
                channel: channel,
                originalCell: original,
                replacementCell: replacement
            )
        }
        return PatternCompositionPlan(
            recipe: recipe,
            scope: scope,
            source: source,
            destination: nil,
            edits: edits
        )
    }

    private static func nativeReleaseSeconds(for instrument: Instrument?) -> Double {
        guard case let .wavetable(wavetable) = instrument else {
            return 4.0 / WavetableMacroCompiler.tickRate
        }
        let envelope = wavetable.synthProgram.amplitudeEnvelope
        let requested = envelope.isEnabled ? envelope.release : 0
        return max(1.0 / WavetableMacroCompiler.tickRate, requested)
    }

    private static func effectiveInstrument(
        in song: PaulincheSong,
        patternIndex: Int,
        channel: Int,
        throughRow: Int
    ) -> Instrument? {
        let pattern = song.patterns[patternIndex]
        var result: Instrument?
        guard throughRow >= 0 else { return nil }
        for row in 0...min(throughRow, pattern.rows.count - 1) {
            guard pattern.rows[row].cells.indices.contains(channel),
                  let reference = pattern.rows[row].cells[channel].instrument
            else { continue }
            if song.instruments.indices.contains(reference) {
                result = song.instruments[reference]
            } else if song.instruments.indices.contains(reference - 1) {
                result = song.instruments[reference - 1]
            }
        }
        return result
    }

    private static func effectiveInstrumentReference(
        in song: PaulincheSong,
        patternIndex: Int,
        channel: Int,
        throughRow: Int
    ) -> Int? {
        let pattern = song.patterns[patternIndex]
        var result: Int?
        guard throughRow >= 0 else { return nil }
        for row in 0...min(throughRow, pattern.rows.count - 1) {
            guard pattern.rows[row].cells.indices.contains(channel),
                  let reference = pattern.rows[row].cells[channel].instrument
            else { continue }
            result = reference
        }
        return result
    }

    private static func effectiveVolume(
        in song: PaulincheSong,
        patternIndex: Int,
        channel: Int,
        throughRow: Int
    ) -> UInt8 {
        let pattern = song.patterns[patternIndex]
        var volume = UInt8(64)
        guard throughRow >= 0 else { return volume }
        for row in 0...min(throughRow, pattern.rows.count - 1) {
            guard pattern.rows[row].cells.indices.contains(channel) else { continue }
            let cell = pattern.rows[row].cells[channel]
            if let reference = cell.instrument {
                let instrument: Instrument? = if song.instruments.indices.contains(reference) {
                    song.instruments[reference]
                } else if song.instruments.indices.contains(reference - 1) {
                    song.instruments[reference - 1]
                } else {
                    nil
                }
                if case let .sample(sample) = instrument {
                    volume = sample.defaultVolume
                } else if instrument != nil {
                    volume = 64
                }
            }
            if let explicitVolume = cell.volume {
                volume = explicitVolume
            } else if let effect = cell.effect,
                      effect.code.uppercased() == "C"
            {
                volume = min(effect.argument, 64)
            }
        }
        return volume
    }

    private static func effectSpan(
        scope: PatternCompositionScope,
        song: PaulincheSong,
        patternIndex: Int,
        source: PatternTimelineNote,
        scopeAnchor: PatternTimelineLocation
    ) throws -> (rows: Range<Int>, destination: PatternTimelineNote?) {
        switch scope {
            case .toNextNote:
                let destination = try nextEditableDestination(in: song, after: source.location)
                guard source.location.row < destination.location.row else {
                    throw PatternCompositionToolError.insufficientRows
                }
                return (source.location.row..<destination.location.row, destination)
            case let .selectedRows(rows):
                let pattern = song.patterns[patternIndex]
                guard rows.lowerBound >= 0,
                      rows.upperBound <= pattern.rows.count,
                      !rows.isEmpty,
                      rows.contains(scopeAnchor.row)
                else {
                    throw PatternCompositionToolError.invalidRowSelection
                }
                return (rows, nil)
        }
    }

    private static func nextEditableDestination(
        in song: PaulincheSong,
        after source: PatternTimelineLocation
    ) throws -> PatternTimelineNote {
        guard let destination = nextNote(in: song, after: source) else {
            throw PatternCompositionToolError.nextNoteNotFound
        }
        guard destination.location.order == source.order,
              destination.location.orderIteration == source.orderIteration,
              destination.location.patternID == source.patternID
        else {
            throw PatternCompositionToolError.nextNoteRequiresArrangementDecision(destination.location)
        }
        return destination
    }

    private static func previousNote(
        in song: PaulincheSong,
        before source: PatternTimelineLocation
    ) -> PatternTimelineNote? {
        guard source.row > 0,
              let pattern = song.patterns.first(where: { $0.id == source.patternID })
        else { return nil }

        for row in stride(from: source.row - 1, through: 0, by: -1) {
            guard pattern.rows.indices.contains(row),
                  pattern.rows[row].cells.indices.contains(source.channel)
            else { continue }
            let cell = pattern.rows[row].cells[source.channel]
            guard let note = cell.note else { continue }
            return PatternTimelineNote(
                location: PatternTimelineLocation(
                    order: source.order,
                    orderIteration: source.orderIteration,
                    row: row,
                    channel: source.channel,
                    patternID: source.patternID
                ),
                note: note,
                cell: cell
            )
        }
        return nil
    }

    private static func pattern(forOrder order: Int, in song: PaulincheSong) -> Pattern? {
        guard song.orders.indices.contains(order) else { return nil }
        let patternID = song.orders[order].patternID
        return song.patterns.first { $0.id == patternID }
    }

    private static func oneRowGlideRate(
        song: PaulincheSong,
        source: PatternTimelineNote,
        destination: PatternTimelineNote,
        glideRow: Int
    ) throws -> Double {
        let streamIndex = rowStreamIndex(
            order: destination.location.order,
            orderIteration: destination.location.orderIteration,
            row: glideRow,
            in: song
        )
        let ticks = PlaybackTiming.effectiveTicksPerRow(
            baseSpeed: song.speed,
            groove: song.groove,
            rowStreamIndex: streamIndex
        )
        let availableTicks = max(1, ticks - 1)
        let sourcePeriod = Int(source.cell.amigaPeriod ?? source.note.amigaPeriod)
        let destinationPeriod = Int(destination.cell.amigaPeriod ?? destination.note.amigaPeriod)
        let periodDistance = abs(destinationPeriod - sourcePeriod)
        let exactRate = max(1, Double(periodDistance) / Double(availableTicks))
        let requiredSpeed = Int(ceil(exactRate))
        guard requiredSpeed <= 255 else {
            throw PatternCompositionToolError.glideTooSteep(requiredSpeed: requiredSpeed)
        }
        return exactRate
    }

    private static func replaceEffect(
        in cell: inout PatternCell,
        with desiredEffect: EffectCommand,
        row: Int,
        channel: Int,
        policy: PatternCompositionEffectConflictPolicy
    ) throws {
        if cell.effect == desiredEffect {
            return
        }
        if let existingEffect = cell.effect {
            switch policy {
                case .reject:
                    throw PatternCompositionToolError.occupiedEffect(row: row, channel: channel)
                case .replaceMatchingCommand:
                    guard existingEffect.code == desiredEffect.code
                            || (isPlainTonePortamento(existingEffect)
                                && isPlainTonePortamento(desiredEffect))
                    else {
                        throw PatternCompositionToolError.occupiedEffect(row: row, channel: channel)
                    }
                case .replaceAll:
                    break
            }
        }
        cell.effect = desiredEffect
    }

    private static func isTonePortamento(_ effect: EffectCommand) -> Bool {
        let code = effect.code.uppercased()
        return code == "3" || code == "5" || code == EffectCommand.preciseTonePortamentoCode
    }

    private static func isPlainTonePortamento(_ effect: EffectCommand) -> Bool {
        let code = effect.code.uppercased()
        return code == "3" || code == EffectCommand.preciseTonePortamentoCode
    }

    private static func rowStreamIndex(
        order: Int,
        orderIteration: Int,
        row: Int,
        in song: PaulincheSong
    ) -> Int {
        var result = 0
        for previousOrder in 0..<min(order, song.orders.count) {
            guard let pattern = pattern(forOrder: previousOrder, in: song) else { continue }
            result += pattern.rows.count * song.repeatCount(forOrder: previousOrder)
        }
        if let pattern = pattern(forOrder: order, in: song) {
            result += pattern.rows.count * max(0, orderIteration)
        }
        return result + max(0, row)
    }
}

private extension PatternCompositionRecipe {
    var isRhythmicGate: Bool {
        if case .rhythmicGate = self { return true }
        return false
    }

    var isNativeNoteOff: Bool {
        if case .nativeNoteOff = self { return true }
        return false
    }
}

enum PatternCompositionEditApplier {
    static func apply(_ edits: [PatternCompositionCellEdit], to song: inout PaulincheSong) -> Bool {
        for edit in edits {
            guard let patternIndex = song.patterns.firstIndex(where: { $0.id == edit.patternID }),
                  song.patterns[patternIndex].rows.indices.contains(edit.row),
                  song.patterns[patternIndex].rows[edit.row].cells.indices.contains(edit.channel),
                  song.patterns[patternIndex].rows[edit.row].cells[edit.channel] == edit.originalCell
            else { return false }
        }

        for edit in edits {
            guard let patternIndex = song.patterns.firstIndex(where: { $0.id == edit.patternID }) else { return false }
            song.patterns[patternIndex].rows[edit.row].cells[edit.channel] = edit.replacementCell
        }
        return true
    }
}
