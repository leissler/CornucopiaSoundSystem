import Foundation

public struct RecordingOptions: Codable, Equatable, Sendable {
    public enum NoteOffBehavior: String, Codable, Sendable {
        case ignore
        case noteCut
    }

    public var replaceExistingCells: Bool
    public var noteOffBehavior: NoteOffBehavior
    /// Monophonic keyboard mode turns simultaneously held notes into a `0xy`
    /// arpeggio on the row of the first chord note instead of stacking rows.
    public var chordsBecomeArpeggios: Bool
    /// How long a released key may stay silent before the release counts as
    /// meant. The player's intent only ever shows in key presses — lifts are
    /// hand mechanics until this window passes without a new press.
    public var chordGraceSeconds: TimeInterval
    /// How long the opening grip may take to assemble. Notes landing within
    /// this window of the first one still merge into its row, even when the
    /// play head has crossed rows in between — nobody grabs a chord on a
    /// single millisecond, and slow grabs still mean one chord.
    public var chordAssemblyGraceSeconds: TimeInterval

    public init(
        replaceExistingCells: Bool = true,
        noteOffBehavior: NoteOffBehavior = .ignore,
        chordsBecomeArpeggios: Bool = false,
        chordGraceSeconds: TimeInterval = 0.25,
        chordAssemblyGraceSeconds: TimeInterval = 0.3
    ) {
        self.replaceExistingCells = replaceExistingCells
        self.noteOffBehavior = noteOffBehavior
        self.chordsBecomeArpeggios = chordsBecomeArpeggios
        self.chordGraceSeconds = max(0, chordGraceSeconds)
        self.chordAssemblyGraceSeconds = max(0, chordAssemblyGraceSeconds)
    }
}

/// Tracks the notes held during recording and the row the first of them was
/// written to, so later chord tones can retro-edit that row into an arpeggio.
/// Owned by the caller (one per input stream) and passed inout.
public struct ChordRecordingContext: Equatable, Sendable {
    struct OpenRow: Equatable, Sendable {
        var patternID: Int
        var row: Int
        var channel: Int
        /// The note the cell currently holds — verified before every
        /// retro-edit so foreign edits invalidate the context.
        var writtenNote: Note
        var instrument: Int?
        var volume: UInt8?
    }

    /// Where the arpeggio effect was last restated, and with which argument.
    /// A `0xy` lives for exactly one row, so a chord held across rows has to
    /// repeat it — and a chord changed mid-hold has to overwrite it.
    struct Continuation: Equatable, Sendable {
        var patternID: Int
        var row: Int
        var channel: Int
        var argument: UInt8
    }

    /// A cell this grip's current gesture has written, for retroactive
    /// convergence: every commit within the grace window of the previous one
    /// belongs to the same gesture of the hand, and once the gesture settles,
    /// all its rows are rewritten to the final grip — the intermediate grips
    /// a re-grip passes through never survive in the pattern.
    struct RowRef: Equatable, Sendable {
        var patternID: Int
        var row: Int
        var channel: Int
    }

    var heldNotes: [Note] = []
    var openRow: OpenRow?
    var lastContinuation: Continuation?
    /// When the current grip began, for the grace window.
    var gripStartedAt: TimeInterval?
    /// The offsets currently being written for this grip.
    var committedArgument: UInt8?
    /// When `committedArgument` last changed — commits closer together than
    /// the grace window chain into one gesture.
    var committedAt: TimeInterval?
    /// The rows written since the gesture began, kept for convergence.
    var committedRows: [RowRef] = []
    /// A released key waits out the grace window before its release counts.
    /// `nil` here with a timestamp set means "stop the arpeggio once the
    /// window closes".
    var pendingRoot: Note?
    var pendingArgument: UInt8?
    var pendingSince: TimeInterval?

    public init() {}

    public var holdsChord: Bool { heldNotes.count >= 2 }

    /// Whether a grip is still writing, including the debounce window in
    /// which the offsets are momentarily unstable.
    public var soundsArpeggio: Bool {
        openRow != nil && (committedArgument != nil || pendingSince != nil)
    }

    mutating func schedule(root: Note?, argument: UInt8?, at time: TimeInterval) {
        guard root != openRow?.writtenNote || argument != committedArgument else {
            pendingRoot = nil
            pendingArgument = nil
            pendingSince = nil
            return
        }
        guard root != pendingRoot || argument != pendingArgument || pendingSince == nil else { return }
        pendingRoot = root
        pendingArgument = argument
        pendingSince = time
    }

    public mutating func reset() {
        heldNotes.removeAll()
        openRow = nil
        lastContinuation = nil
        gripStartedAt = nil
        committedArgument = nil
        committedAt = nil
        committedRows.removeAll()
        pendingRoot = nil
        pendingArgument = nil
        pendingSince = nil
    }
}

/// What a recorded note-on turned into — the caller surfaces this as status.
public enum ChordRecordingOutcome: Equatable, Sendable {
    case none
    case note
    case arpeggio(root: Note, argument: UInt8)
    /// The chord spans more than 15 semitones and stays a single note.
    case arpeggioSpanTooWide
}

public enum PatternRecorder {
    public static func recordNoteOn(
        _ note: Note,
        velocity: UInt8,
        instrumentOverride: Int? = nil,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions()
    ) {
        var context = ChordRecordingContext()
        _ = recordNoteOn(
            note,
            velocity: velocity,
            instrumentOverride: instrumentOverride,
            state: &state,
            options: options,
            context: &context
        )
    }

    @discardableResult
    public static func recordNoteOn(
        _ note: Note,
        velocity: UInt8,
        instrumentOverride: Int? = nil,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions(),
        eventTime: TimeInterval = 0,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        guard state.playback.isRecording else {
            context.reset()
            return .none
        }

        if options.chordsBecomeArpeggios {
            let wasHoldingSomething = !context.heldNotes.isEmpty
            context.heldNotes.removeAll { $0.midiNote == note.midiNote }
            context.heldNotes.append(note)
            if !wasHoldingSomething {
                context.gripStartedAt = eventTime
            }

            if context.heldNotes.count >= 2, let open = context.openRow {
                // Still assembling the grip — grow the row the first note
                // wrote, even if the play head has since crossed into the
                // next row.
                if withinAssemblyGrace(context, eventTime: eventTime, options: options)
                    || openRowStillUnderTheCursor(open, state: state) {
                    return retroEditOpenRowAsArpeggio(at: eventTime, state: &state, options: options, context: &context)
                }
                // Reshaping a grip that is already sounding must not restate
                // the note — that would retrigger what the ear hears as one
                // continuous sound. Only the offsets move, and they move NOW:
                // a key press is a deliberate act, so it commits immediately
                // and cancels any release-armed stop — that is what keeps a
                // fast re-grip through a single held note free of dropouts.
                // `0xy` cannot reach below its own note, so a moved root is
                // the one case needing a new event.
                if case let .arpeggio(encoding) = ChordArpeggio.encode(context.heldNotes),
                   encoding.rootNote == open.writtenNote {
                    commitArgument(encoding.effectArgument, at: eventTime, state: &state, options: options, context: &context)
                    return .arpeggio(root: encoding.rootNote, argument: encoding.effectArgument)
                }
            }
        } else {
            context.reset()
        }

        let current = state.cell() ?? PatternCell()
        guard options.replaceExistingCells || current.isEmpty else { return .none }

        let volume = velocityToTrackerVolume(velocity)
        let instrument = instrumentOverride ?? state.selectedInstrument ?? current.instrument
        state.setCell(PatternCell(
            note: note,
            instrument: instrument,
            volume: volume,
            effect: current.effect
        ))
        var outcome = ChordRecordingOutcome.note
        if options.chordsBecomeArpeggios, let patternIndex = state.currentPatternIndex {
            context.openRow = ChordRecordingContext.OpenRow(
                patternID: state.song.patterns[patternIndex].id,
                row: state.cursor.row,
                channel: state.cursor.channel,
                writtenNote: note,
                instrument: instrument,
                volume: volume
            )
            context.lastContinuation = nil
            // A genuinely new root while keys are down: the event starts here
            // and immediately carries the whole grip.
            if context.heldNotes.count >= 2 {
                outcome = retroEditOpenRowAsArpeggio(at: eventTime, state: &state, options: options, context: &context)
            }
        }
        PaulincheCommandExecutor.execute(.cursorDown, state: &state)
        return outcome
    }

    private static func withinAssemblyGrace(
        _ context: ChordRecordingContext,
        eventTime: TimeInterval,
        options: RecordingOptions
    ) -> Bool {
        guard let started = context.gripStartedAt else { return false }
        return eventTime - started <= options.chordAssemblyGraceSeconds
    }

    /// Commits new offsets. Commits closer together than the grace window
    /// belong to one gesture of the hand, and a gesture converges: every row
    /// it has written so far is rewritten to the newest grip, so the
    /// intermediate states a re-grip passes through — the new finger down
    /// before the old one lifts — leave no trace once the hand settles.
    private static func commitArgument(
        _ argument: UInt8,
        at eventTime: TimeInterval,
        state: inout PaulincheAppState,
        options: RecordingOptions,
        context: inout ChordRecordingContext
    ) {
        let continuesGesture = context.committedAt.map { eventTime - $0 <= options.chordGraceSeconds } ?? false
        if continuesGesture {
            rewriteGestureRows(context.committedRows, argument: argument, state: &state)
        } else {
            context.committedRows.removeAll()
        }
        context.committedArgument = argument
        context.committedAt = eventTime
        context.pendingRoot = nil
        context.pendingArgument = nil
        context.pendingSince = nil
    }

    private static func rewriteGestureRows(
        _ rows: [ChordRecordingContext.RowRef],
        argument: UInt8,
        state: inout PaulincheAppState
    ) {
        for ref in rows {
            guard let patternIndex = state.song.patterns.firstIndex(where: { $0.id == ref.patternID }),
                  state.song.patterns[patternIndex].rows.indices.contains(ref.row),
                  state.song.patterns[patternIndex].rows[ref.row].cells.indices.contains(ref.channel)
            else { continue }
            var cell = state.song.patterns[patternIndex].rows[ref.row].cells[ref.channel]
            guard cell.effect?.code.uppercased() == "0" else { continue }
            cell.effect = EffectCommand(code: "0", argument: argument)
            state.song.patterns[patternIndex].rows[ref.row].cells[ref.channel] = cell
        }
    }

    /// Step edit has no play head, so a chord always grows on the row its
    /// first note wrote. While the transport runs the head moves on, and a
    /// later chord tone belongs where it was actually played.
    private static func openRowStillUnderTheCursor(
        _ open: ChordRecordingContext.OpenRow,
        state: PaulincheAppState
    ) -> Bool {
        guard state.playback.isPlaying else { return true }
        guard let patternIndex = state.currentPatternIndex else { return false }
        return state.song.patterns[patternIndex].id == open.patternID && state.cursor.row == open.row
    }

    public static func recordNoteOff(
        _ note: Note,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions()
    ) {
        var context = ChordRecordingContext()
        recordNoteOff(note, state: &state, options: options, eventTime: 0, context: &context)
    }

    public static func recordNoteOff(
        _ note: Note,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions(),
        eventTime: TimeInterval = 0,
        context: inout ChordRecordingContext
    ) {
        if options.chordsBecomeArpeggios {
            context.heldNotes.removeAll { $0.midiNote == note.midiNote }
            if context.heldNotes.isEmpty {
                context.reset()
            } else {
                // Partial release. Two cases, split by whether the last
                // commit is still young: inside a gesture (the new finger
                // landed before this one lifted) the release REVEALS the
                // intended grip, so it converges the gesture immediately —
                // that is what erases the four-note transients a legato
                // re-grip writes. A revealed new root needs a fresh note event
                // because 0xy cannot express a pitch below its root. Outside
                // a gesture a release only arms the delayed transition;
                // lifting alone never writes immediately.
                let withinGesture = context.committedAt.map { eventTime - $0 <= options.chordGraceSeconds } ?? false
                if case let .arpeggio(encoding) = ChordArpeggio.encode(context.heldNotes) {
                    if withinGesture {
                        if encoding.rootNote == context.openRow?.writtenNote {
                            commitArgument(encoding.effectArgument, at: eventTime, state: &state, options: options, context: &context)
                        } else {
                            _ = commitRootTransition(encoding, at: eventTime, state: &state, options: options, context: &context)
                        }
                    } else {
                        context.schedule(root: encoding.rootNote, argument: encoding.effectArgument, at: eventTime)
                    }
                } else {
                    context.schedule(root: nil, argument: nil, at: eventTime)
                }
                // A note cut here would truncate a chord that still sounds.
                return
            }
        }

        guard state.playback.isRecording else { return }
        guard options.noteOffBehavior == .noteCut else { return }
        let current = state.cell() ?? PatternCell()
        guard options.replaceExistingCells || current.isEmpty else { return }
        state.setCell(PatternCell(
            note: current.note,
            instrument: current.instrument,
            volume: current.volume,
            effect: .noteCut(),
            amigaPeriod: current.amigaPeriod
        ))
        PaulincheCommandExecutor.execute(.cursorDown, state: &state)
    }

    /// Commits an arpeggio whose root changed. The earliest row owned by the
    /// current hand gesture becomes the new note event; later gesture rows are
    /// its 0xy continuations. If the release was already settled, history is
    /// left alone and the current play-head row starts the new event.
    @discardableResult
    private static func commitRootTransition(
        _ encoding: ChordArpeggio.Encoding,
        at eventTime: TimeInterval,
        state: inout PaulincheAppState,
        options: RecordingOptions,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        guard let open = context.openRow else { return .none }

        var rows = context.committedRows
        if rows.isEmpty {
            if state.playback.isPlaying, let patternIndex = state.currentPatternIndex {
                rows = [ChordRecordingContext.RowRef(
                    patternID: state.song.patterns[patternIndex].id,
                    row: state.cursor.row,
                    channel: open.channel
                )]
            } else {
                rows = [ChordRecordingContext.RowRef(
                    patternID: open.patternID,
                    row: open.row,
                    channel: open.channel
                )]
            }
        }
        rows = rows.reduce(into: []) { uniqueRows, row in
            if !uniqueRows.contains(row) { uniqueRows.append(row) }
        }
        guard let first = rows.first,
              let firstPatternIndex = state.song.patterns.firstIndex(where: { $0.id == first.patternID }),
              state.song.patterns[firstPatternIndex].rows.indices.contains(first.row),
              state.song.patterns[firstPatternIndex].rows[first.row].cells.indices.contains(first.channel)
        else { return .none }

        let existing = state.song.patterns[firstPatternIndex].rows[first.row].cells[first.channel]
        let wasOpenRow = first.patternID == open.patternID
            && first.row == open.row
            && first.channel == open.channel
            && existing.note == open.writtenNote
        let wasLastContinuation = context.lastContinuation.map {
            $0.patternID == first.patternID
                && $0.row == first.row
                && $0.channel == first.channel
                && existing.effect?.code.uppercased() == "0"
                && existing.effect?.argument == $0.argument
        } ?? false
        guard options.replaceExistingCells || existing.isEmpty || wasOpenRow || wasLastContinuation else {
            return .none
        }

        let instrument = open.instrument ?? existing.instrument
        let volume = open.volume ?? existing.volume
        state.song.patterns[firstPatternIndex].rows[first.row].cells[first.channel] = PatternCell(
            note: encoding.rootNote,
            instrument: instrument,
            volume: volume,
            effect: EffectCommand(code: "0", argument: encoding.effectArgument)
        )

        for row in rows.dropFirst() {
            guard let patternIndex = state.song.patterns.firstIndex(where: { $0.id == row.patternID }),
                  state.song.patterns[patternIndex].rows.indices.contains(row.row),
                  state.song.patterns[patternIndex].rows[row.row].cells.indices.contains(row.channel)
            else { continue }
            var cell = state.song.patterns[patternIndex].rows[row.row].cells[row.channel]
            guard cell.note == nil, cell.effect?.code.uppercased() == "0" else { continue }
            cell.effect = EffectCommand(code: "0", argument: encoding.effectArgument)
            state.song.patterns[patternIndex].rows[row.row].cells[row.channel] = cell
        }

        context.openRow = ChordRecordingContext.OpenRow(
            patternID: first.patternID,
            row: first.row,
            channel: first.channel,
            writtenNote: encoding.rootNote,
            instrument: instrument,
            volume: volume
        )
        context.committedArgument = encoding.effectArgument
        context.committedAt = eventTime
        context.committedRows = rows
        context.pendingRoot = nil
        context.pendingArgument = nil
        context.pendingSince = nil
        if let last = rows.last {
            context.lastContinuation = ChordRecordingContext.Continuation(
                patternID: last.patternID,
                row: last.row,
                channel: last.channel,
                argument: encoding.effectArgument
            )
        }
        return .arpeggio(root: encoding.rootNote, argument: encoding.effectArgument)
    }

    private static func commitPendingGrip(
        at eventTime: TimeInterval,
        state: inout PaulincheAppState,
        options: RecordingOptions,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        guard let since = context.pendingSince,
              eventTime - since >= options.chordGraceSeconds
        else { return .none }

        let root = context.pendingRoot
        let argument = context.pendingArgument
        context.pendingRoot = nil
        context.pendingArgument = nil
        context.pendingSince = nil
        // The grace window has closed. This is a settled transition, so rows
        // belonging to the previous gesture are immutable history.
        context.committedRows.removeAll()

        guard let root, let argument else {
            context.committedArgument = nil
            context.committedAt = eventTime
            return .none
        }
        if root == context.openRow?.writtenNote {
            commitArgument(argument, at: eventTime, state: &state, options: options, context: &context)
            return .arpeggio(root: root, argument: argument)
        }
        return commitRootTransition(
            ChordArpeggio.Encoding(rootNote: root, effectArgument: argument),
            at: eventTime,
            state: &state,
            options: options,
            context: &context
        )
    }

    /// Restates the held chord's arpeggio on the row the play head has
    /// reached. Without this a live-recorded chord would arpeggiate for a
    /// single row and then fall back to a plain sustained note, because `0xy`
    /// is scoped to its row. Only ever fills a cell that has neither a note
    /// nor an effect of its own, so nothing recorded earlier is clobbered.
    @discardableResult
    public static func continueChordArpeggio(
        row: Int,
        state: inout PaulincheAppState,
        options: RecordingOptions = RecordingOptions(),
        eventTime: TimeInterval = 0,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        let pendingOutcome = commitPendingGrip(
            at: eventTime,
            state: &state,
            options: options,
            context: &context
        )
        guard state.playback.isRecording,
              options.chordsBecomeArpeggios,
              let open = context.openRow,
              let argument = context.committedArgument,
              let patternIndex = state.currentPatternIndex,
              state.song.patterns[patternIndex].rows.indices.contains(row),
              state.song.patterns[patternIndex].rows[row].cells.indices.contains(open.channel)
        else { return pendingOutcome }

        let continuation = ChordRecordingContext.Continuation(
            patternID: state.song.patterns[patternIndex].id,
            row: row,
            channel: open.channel,
            argument: argument
        )
        guard continuation != context.lastContinuation else { return pendingOutcome }

        let cell = state.song.patterns[patternIndex].rows[row].cells[open.channel]
        // A row that already carries a note or a foreign effect belongs to
        // something else — the sustained arpeggio yields rather than
        // overwrite it. Its own earlier write is fair game, so a chord
        // changed mid-row updates instead of being ignored.
        let isOwnEarlierWrite = context.lastContinuation.map {
            $0.patternID == continuation.patternID && $0.row == row && $0.channel == open.channel
        } ?? false
        guard cell.note == nil,
              cell.effect == nil || (isOwnEarlierWrite && cell.effect?.code.uppercased() == "0")
        else { return pendingOutcome }

        state.song.patterns[patternIndex].rows[row].cells[open.channel] = PatternCell(
            note: nil,
            instrument: cell.instrument,
            volume: cell.volume,
            effect: EffectCommand(code: "0", argument: argument),
            amigaPeriod: cell.amigaPeriod
        )
        context.lastContinuation = continuation
        // Rows written while the commit is still young belong to the running
        // gesture and may yet be converged onto its final grip. A settled
        // hold accrues nothing, so the list stays a handful of rows.
        if let committedAt = context.committedAt, eventTime - committedAt <= options.chordGraceSeconds {
            context.committedRows.append(ChordRecordingContext.RowRef(
                patternID: continuation.patternID,
                row: row,
                channel: open.channel
            ))
        }
        return .arpeggio(root: open.writtenNote, argument: argument)
    }

    /// Rewrites the open row as root note + `0xy` from the currently held
    /// chord. The cursor stays put — the chord grows in place. While the
    /// transport runs, the rows the play head crossed during assembly are
    /// backfilled too: they are part of the chord's duration by intention,
    /// and skipping them left a hole right after the note.
    private static func retroEditOpenRowAsArpeggio(
        at eventTime: TimeInterval,
        state: inout PaulincheAppState,
        options: RecordingOptions,
        context: inout ChordRecordingContext
    ) -> ChordRecordingOutcome {
        guard let open = context.openRow,
              let patternIndex = state.song.patterns.firstIndex(where: { $0.id == open.patternID }),
              state.song.patterns[patternIndex].rows.indices.contains(open.row),
              state.song.patterns[patternIndex].rows[open.row].cells.indices.contains(open.channel),
              state.song.patterns[patternIndex].rows[open.row].cells[open.channel].note == open.writtenNote
        else {
            context.openRow = nil
            return .none
        }

        switch ChordArpeggio.encode(context.heldNotes) {
            case .single:
                return .none
            case .unencodable:
                return .arpeggioSpanTooWide
            case let .arpeggio(encoding):
                commitArgument(encoding.effectArgument, at: eventTime, state: &state, options: options, context: &context)
                let existing = state.song.patterns[patternIndex].rows[open.row].cells[open.channel]
                state.song.patterns[patternIndex].rows[open.row].cells[open.channel] = PatternCell(
                    note: encoding.rootNote,
                    instrument: open.instrument ?? existing.instrument,
                    volume: open.volume ?? existing.volume,
                    effect: EffectCommand(code: "0", argument: encoding.effectArgument)
                )
                context.openRow?.writtenNote = encoding.rootNote
                let openRef = ChordRecordingContext.RowRef(patternID: open.patternID, row: open.row, channel: open.channel)
                if !context.committedRows.contains(openRef) {
                    context.committedRows.append(openRef)
                }
                // This row is now covered, so a live continuation starts at
                // the next row rather than rewriting what was just placed.
                context.lastContinuation = ChordRecordingContext.Continuation(
                    patternID: open.patternID,
                    row: open.row,
                    channel: open.channel,
                    argument: encoding.effectArgument
                )
                backfillAssemblyRows(open: open, argument: encoding.effectArgument, patternIndex: patternIndex, state: &state, context: &context)
                return .arpeggio(root: encoding.rootNote, argument: encoding.effectArgument)
        }
    }

    /// Fills the rows between the opening note and the play head with the
    /// grip's effect. Only while playing (step edit's cursor advance is not a
    /// play head), only within the opening pattern, and only into cells that
    /// carry nothing of their own.
    private static func backfillAssemblyRows(
        open: ChordRecordingContext.OpenRow,
        argument: UInt8,
        patternIndex: Int,
        state: inout PaulincheAppState,
        context: inout ChordRecordingContext
    ) {
        guard state.playback.isPlaying,
              state.currentPatternIndex == patternIndex,
              state.cursor.row > open.row
        else { return }
        let lastRow = min(state.cursor.row, state.song.patterns[patternIndex].rows.count - 1)
        for row in (open.row + 1)...lastRow {
            let cell = state.song.patterns[patternIndex].rows[row].cells[open.channel]
            guard cell.note == nil, cell.effect == nil else { continue }
            state.song.patterns[patternIndex].rows[row].cells[open.channel] = PatternCell(
                note: nil,
                instrument: cell.instrument,
                volume: cell.volume,
                effect: EffectCommand(code: "0", argument: argument),
                amigaPeriod: cell.amigaPeriod
            )
            context.committedRows.append(ChordRecordingContext.RowRef(patternID: open.patternID, row: row, channel: open.channel))
            context.lastContinuation = ChordRecordingContext.Continuation(
                patternID: open.patternID,
                row: row,
                channel: open.channel,
                argument: argument
            )
        }
    }

    private static func velocityToTrackerVolume(_ velocity: UInt8) -> UInt8 {
        UInt8((Double(min(127, velocity)) / 127.0 * 64.0).rounded())
    }
}
