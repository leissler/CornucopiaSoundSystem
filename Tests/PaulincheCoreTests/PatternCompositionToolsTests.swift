import XCTest
@testable import PaulincheCore

final class PatternCompositionToolsTests: XCTestCase {
    func testGlidePlanTargetsNextNoteAndFillsPortamentoChain() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.source.note, Note(.c, octave: 2))
        XCTAssertEqual(plan.destination?.note, Note(.c, octave: 4))
        XCTAssertEqual(plan.edits.count, 16)
        XCTAssertEqual(plan.glideSpeed, 0x09)
        XCTAssertEqual(plan.edits[0].row, 1)
        XCTAssertEqual(plan.edits[0].replacementCell.note, Note(.c, octave: 4))
        XCTAssertEqual(plan.edits[0].replacementCell.amigaPeriod, Note(.c, octave: 4).amigaPeriod)
        let exactRate = Double(Note(.c, octave: 2).amigaPeriod - Note(.c, octave: 4).amigaPeriod) / 75
        assertPreciseGlide(
            plan.edits[0].replacementCell.effect,
            argument: EffectCommand.encodedTonePortamentoRateArgument(exactRate),
            rate: exactRate
        )
        assertPreciseGlide(plan.edits[1].replacementCell.effect, argument: 0x00, rate: exactRate)

        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[1].cells[0], plan.edits[0].replacementCell)
        assertPreciseGlide(song.patterns[0].rows[15].cells[0].effect, argument: 0x00, rate: exactRate)
        XCTAssertEqual(song.patterns[0].rows[16].cells[0].note, Note(.c, octave: 4))
        assertPreciseGlide(song.patterns[0].rows[16].cells[0].effect, argument: 0x00, rate: exactRate)
    }

    func testRetriggerGlidePreservesNormalDestinationNote() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .retrigger),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.edits.count, 15)
        XCTAssertFalse(plan.edits.contains { $0.row == 16 })
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[16].cells[0].note, Note(.c, octave: 4))
        XCTAssertNil(song.patterns[0].rows[16].cells[0].effect)
    }

    func testGlideCanStartOnEmptyRowAfterHoldingPreviousNote() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.source.location.row, 0)
        XCTAssertEqual(plan.source.note, Note(.c, octave: 2))
        XCTAssertEqual(plan.destination?.location.row, 16)
        XCTAssertEqual(plan.glideSpeed, 0x11)
        XCTAssertEqual(plan.edits.map(\.row), Array(8...16))
        XCTAssertEqual(plan.edits[0].replacementCell.note, Note(.c, octave: 4))
        let exactRate = Double(Note(.c, octave: 2).amigaPeriod - Note(.c, octave: 4).amigaPeriod) / 40
        assertPreciseGlide(
            plan.edits[0].replacementCell.effect,
            argument: EffectCommand.encodedTonePortamentoRateArgument(exactRate),
            rate: exactRate
        )
        assertPreciseGlide(plan.edits[1].replacementCell.effect, argument: 0, rate: exactRate)
        XCTAssertFalse(plan.edits.contains { (1...7).contains($0.row) })

        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertTrue(song.patterns[0].rows[7].cells[0].isEmpty)
        XCTAssertEqual(song.patterns[0].rows[8].cells[0], plan.edits[0].replacementCell)
        assertPreciseGlide(song.patterns[0].rows[16].cells[0].effect, argument: 0, rate: exactRate)
    }

    func testGlideOnEmptyRowRequiresPreviousNoteInChannel() {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )) { error in
            XCTAssertEqual(error as? PatternCompositionToolError, .previousGlideNoteNotFound)
        }
    }

    func testGlideOnEmptyRowCanRetriggerAtDestination() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 2), instrument: 0)
        song.patterns[0].rows[16].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)

        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .retrigger),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.edits.map(\.row), Array(8..<16))
        XCTAssertFalse(plan.edits.contains { $0.row == 16 })
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        let exactRate = Double(Note(.c, octave: 2).amigaPeriod - Note(.c, octave: 4).amigaPeriod) / 40
        assertPreciseGlide(
            song.patterns[0].rows[8].cells[0].effect,
            argument: EffectCommand.encodedTonePortamentoRateArgument(exactRate),
            rate: exactRate
        )
        XCTAssertNil(song.patterns[0].rows[16].cells[0].effect)
    }

    func testLongShallowGlideUsesFractionalRateAcrossEveryTick() throws {
        var song = PaulincheSong(speed: 6)
        let source = Note(.c, octave: 5)
        let destination = Note(.aSharp, octave: 4)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: source, instrument: 0)
        song.patterns[0].rows[18].cells[0] = PatternCell(note: destination, instrument: 0)

        let plan = try PatternCompositionTools.plan(
            .glideToNextNote(arrival: .legato),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        let exactRate = Double(Int(destination.amigaPeriod) - Int(source.amigaPeriod)) / 50
        XCTAssertEqual(exactRate, 0.26, accuracy: 0.000_001)
        XCTAssertEqual(plan.edits.map(\.row), Array(8...18))
        for (index, edit) in plan.edits.enumerated() {
            assertPreciseGlide(
                edit.replacementCell.effect,
                argument: index == 0 ? EffectCommand.encodedTonePortamentoRateArgument(exactRate) : 0,
                rate: exactRate
            )
        }
    }

    func testConvertSelectionToLegatoConnectsEverySelectedChannelWithoutRetrigger() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3), instrument: 0)
        song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        song.patterns[0].rows[2].cells[1] = PatternCell(note: Note(.e, octave: 3), instrument: 0)
        song.patterns[0].rows[10].cells[1] = PatternCell(note: Note(.a, octave: 3), instrument: 0)
        song.patterns[0].rows[6].cells[2] = PatternCell(note: Note(.f, octave: 3), instrument: 0)
        let selection = PatternEventSelection(
            anchorRow: 0,
            headRow: 12,
            channelScope: .channels(anchor: 0, head: 1)
        )

        let plan = try PatternCompositionTools.planLegatoSelection(
            arrival: .legato,
            in: song,
            at: 0,
            selection: selection
        )

        XCTAssertEqual(plan.recipe, .convertSelectionToLegato(arrival: .legato))
        XCTAssertEqual(plan.glideCount, 3)
        XCTAssertEqual(plan.edits.map { [$0.row, $0.channel] }, [[4, 0], [8, 0], [10, 1]])
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[4].cells[0].note, Note(.g, octave: 3))
        XCTAssertEqual(song.patterns[0].rows[8].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(song.patterns[0].rows[10].cells[1].note, Note(.a, octave: 3))
        XCTAssertEqual(
            song.patterns[0].rows[4].cells[0].effect?.code,
            EffectCommand.preciseTonePortamentoCode
        )
        XCTAssertEqual(
            song.patterns[0].rows[8].cells[0].effect?.code,
            EffectCommand.preciseTonePortamentoCode
        )
        XCTAssertEqual(
            song.patterns[0].rows[10].cells[1].effect?.code,
            EffectCommand.preciseTonePortamentoCode
        )
        XCTAssertNil(song.patterns[0].rows[6].cells[2].effect)
    }

    func testConvertSelectionToLegatoTiesNotesWithoutGlideRows() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3), instrument: 0)
        song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.c, octave: 4))
        let selection = PatternEventSelection(anchorRow: 0, headRow: 12, channelScope: .channels(anchor: 0, head: 0))

        let plan = try PatternCompositionTools.planLegatoSelection(arrival: .tie, in: song, at: 0, selection: selection)

        XCTAssertEqual(plan.glideCount, 2)
        XCTAssertEqual(plan.edits.map(\.row), [4, 8])
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertNil(song.patterns[0].rows[0].cells[0].effect)
        XCTAssertEqual(song.patterns[0].rows[4].cells[0].effect, .legato())
        XCTAssertEqual(song.patterns[0].rows[8].cells[0].effect, .legato())
        XCTAssertTrue((1..<4).allSatisfy { song.patterns[0].rows[$0].cells[0].isEmpty })
    }

    func testConvertSelectionToLegatoCanGlideBeforeRetriggeringNotes() throws {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3), instrument: 0)
        song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0)
        let selection = PatternEventSelection(
            anchorRow: 0,
            headRow: 9,
            channelScope: .channel(0)
        )

        let plan = try PatternCompositionTools.planLegatoSelection(
            arrival: .retrigger,
            in: song,
            at: 0,
            selection: selection
        )

        XCTAssertEqual(plan.glideCount, 2)
        XCTAssertEqual(plan.edits.map(\.row), [3, 7])
        XCTAssertEqual(plan.edits[0].replacementCell.note, Note(.g, octave: 3))
        XCTAssertEqual(plan.edits[1].replacementCell.note, Note(.c, octave: 4))
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[3].cells[0].note, Note(.g, octave: 3))
        XCTAssertEqual(
            song.patterns[0].rows[3].cells[0].effect?.code,
            EffectCommand.preciseTonePortamentoCode
        )
        XCTAssertNil(song.patterns[0].rows[4].cells[0].effect)
        XCTAssertNil(song.patterns[0].rows[8].cells[0].effect)
    }

    func testConvertSelectionRetriggerRequiresAnEmptyLeadInRow() {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[3].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3), instrument: 0)
        let selection = PatternEventSelection(
            anchorRow: 3,
            headRow: 5,
            channelScope: .channel(0)
        )

        XCTAssertThrowsError(try PatternCompositionTools.planLegatoSelection(
            arrival: .retrigger,
            in: song,
            at: 0,
            selection: selection
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .retriggerGlideNeedsGap(row: 4, channel: 0)
            )
        }
    }

    func testConvertSelectionRetriggerDoesNotSilentlyRemoveCombinedPortamentoEffect() {
        var song = PaulincheSong(speed: 6)
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[4].cells[0] = PatternCell(
            note: Note(.g, octave: 3),
            instrument: 0,
            effect: EffectCommand(code: "5", argument: 0x10)
        )
        let selection = PatternEventSelection(
            anchorRow: 0,
            headRow: 5,
            channelScope: .channel(0)
        )

        XCTAssertThrowsError(try PatternCompositionTools.planLegatoSelection(
            arrival: .retrigger,
            in: song,
            at: 0,
            selection: selection,
            effectConflictPolicy: .replaceMatchingCommand
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedEffect(row: 4, channel: 0)
            )
        }
    }

    func testArpeggioPlanFillsRowsUntilNextNoteAndPreservesNotes() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[4].cells[1] = PatternCell(note: Note(.a, octave: 3), instrument: 2, volume: 40)
        song.patterns[0].rows[8].cells[1] = PatternCell(note: Note(.c, octave: 4), instrument: 2)

        let plan = try PatternCompositionTools.plan(
            .arpeggioToNextNote(.minor),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 1, patternID: 0)
        )

        XCTAssertEqual(plan.edits.map(\.row), [4, 5, 6, 7])
        XCTAssertEqual(plan.edits.map(\.replacementCell.effect), Array(repeating: EffectCommand(code: "0", argument: 0x37), count: 4))
        XCTAssertEqual(plan.edits[0].replacementCell.note, Note(.a, octave: 3))
        XCTAssertEqual(plan.edits[0].replacementCell.instrument, 2)
        XCTAssertEqual(plan.edits[0].replacementCell.volume, 40)
    }

    func testVibratoAndTremoloRecipesUseRequestedParameters() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.e, octave: 3))
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.g, octave: 3))

        let vibrato = try PatternCompositionTools.plan(
            .vibratoToNextNote(parameter: 0x24),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )
        let tremolo = try PatternCompositionTools.plan(
            .tremoloToNextNote(parameter: 0x46),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )

        XCTAssertEqual(vibrato.edits.map(\.replacementCell.effect), Array(repeating: EffectCommand(code: "4", argument: 0x24), count: 2))
        XCTAssertEqual(tremolo.edits.map(\.replacementCell.effect), Array(repeating: EffectCommand(code: "7", argument: 0x46), count: 2))
    }

    func testSustainedRecipeUsesSelectedRowsWithoutRequiringNextNote() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[2].cells[1] = PatternCell(note: Note(.e, octave: 3))

        let plan = try PatternCompositionTools.plan(
            .vibratoToNextNote(parameter: 0x35),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 2, channel: 1, patternID: 0),
            scope: .selectedRows(2..<7)
        )

        XCTAssertEqual(plan.scope, .selectedRows(2..<7))
        XCTAssertNil(plan.destination)
        XCTAssertEqual(plan.edits.map(\.row), [2, 3, 4, 5, 6])
        XCTAssertEqual(
            plan.edits.map(\.replacementCell.effect),
            Array(repeating: EffectCommand(code: "4", argument: 0x35), count: 5)
        )
    }

    func testRhythmicGateRepeatsCustomPatternAndRestoresAfterSelection() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[1].cells[0].effect = EffectCommand(code: "4", argument: 0x35)

        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(
                steps: [true, false, false],
                openVolume: 0x30
            )),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<6)
        )

        XCTAssertEqual(plan.edits.map(\.row), [0, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(
            plan.edits.map { $0.replacementCell.volume },
            [0x30, 0, 0, 0x30, 0, 0, 0x30]
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[1].cells[0].effect, EffectCommand(code: "4", argument: 0x35))
        XCTAssertEqual(song.patterns[0].rows[6].cells[0].volume, 0x30)
    }

    func testRhythmicGateSelectionCanStartAfterHeldNote() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[1].cells[2] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 3,
            volume: 40
        )

        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(
                steps: [true, false, false],
                openVolume: 0x30
            )),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 11, channel: 2, patternID: 0),
            scope: .selectedRows(8..<14)
        )

        XCTAssertEqual(plan.source.location.row, 1)
        XCTAssertEqual(plan.source.note, Note(.c, octave: 4))
        XCTAssertEqual(plan.edits.map(\.row), Array(8...14))
        XCTAssertEqual(
            plan.edits.map { $0.replacementCell.volume },
            [0x30, 0, 0, 0x30, 0, 0, 0x30]
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[1].cells[2].note, Note(.c, octave: 4))
        XCTAssertTrue(song.patterns[0].rows[7].cells[2].isEmpty)
        XCTAssertEqual(song.patterns[0].rows[8].cells[2].volume, 0x30)
        XCTAssertEqual(song.patterns[0].rows[14].cells[2].volume, 0x30)
    }

    func testRhythmicGateOnEmptySelectionRequiresPreviousHeldNote() {
        let song = PaulincheSong()

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(steps: [true, false])),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 9, channel: 1, patternID: 0),
            scope: .selectedRows(8..<12)
        )) { error in
            XCTAssertEqual(error as? PatternCompositionToolError, .previousGateNoteNotFound)
        }
    }

    func testFastRhythmicGateCompilesCustomPatternIntoNativeRowMasks() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.c, octave: 4))

        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(
                steps: [true, false, false, true],
                openVolume: 0x30,
                rate: .triple
            )),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 1, patternID: 0),
            scope: .selectedRows(0..<3)
        )

        XCTAssertEqual(plan.edits.map(\.row), [0, 1, 2])
        XCTAssertEqual(plan.edits.map { $0.replacementCell.volume }, [0x30, 0x30, 0x30])
        XCTAssertEqual(
            plan.edits.map { $0.replacementCell.effect },
            [
                .rhythmicGate(multiplier: 3, mask: 0b001),
                .rhythmicGate(multiplier: 3, mask: 0b011),
                .rhythmicGate(multiplier: 3, mask: 0b110),
            ]
        )
    }

    func testFastRhythmicGateRejectsAnotherEffectInItsRows() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            effect: EffectCommand(code: "0", argument: 0x47)
        )

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(
                steps: [true, false],
                rate: .double
            )),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<2)
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedEffect(row: 0, channel: 0)
            )
        }
    }

    func testRhythmicGateRejectsExistingDifferentVolumeWithoutMutation() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[1].cells[0].volume = 32
        let original = song

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(steps: [true, false])),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<4)
        )) { error in
            XCTAssertEqual(error as? PatternCompositionToolError, .occupiedVolume(row: 1, channel: 0))
        }
        XCTAssertEqual(song, original)
    }

    func testRhythmicGateReplaceAllPolicyCanOverwriteVolumeConflict() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[1].cells[0].volume = 32

        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(PatternGatePattern(steps: [true, false])),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            scope: .selectedRows(0..<4),
            effectConflictPolicy: .replaceAll
        )

        let edit = try XCTUnwrap(plan.edits.first { $0.row == 1 })
        XCTAssertEqual(edit.originalCell.volume, 32)
        XCTAssertEqual(edit.replacementCell.volume, 0)
    }

    func testGatePreviewBuilderCreatesDisposableLoopUsingCompositionSemantics() throws {
        let instrument = Instrument.sample(SampleInstrument(
            name: "Preview",
            metadata: SampleMetadata(frameCount: 4, sampleRate: 44_100, channelCount: 1),
            frames: [0, 0.5, -0.5, 0]
        ))

        let preview = try PatternGatePreviewBuilder.makeSong(
            pattern: PatternGatePattern(
                steps: [true, false, true, false],
                openVolume: 53,
                rate: .triple
            ),
            note: Note(.c, octave: 4),
            amigaPeriod: 428,
            instrument: instrument,
            tempo: 125,
            speed: 6,
            playbackMode: .paulincheNative,
            groove: [6, 7]
        )

        XCTAssertEqual(preview.channelCount, 1)
        XCTAssertEqual(preview.patterns[0].rows.count, PatternGatePreviewBuilder.rowCount)
        XCTAssertEqual(preview.patterns[0].rows[0].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(preview.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertEqual(preview.patterns[0].rows[0].cells[0].amigaPeriod, 428)
        XCTAssertEqual(preview.patterns[0].rows[0].cells[0].volume, 53)
        XCTAssertEqual(
            preview.patterns[0].rows[0].cells[0].effect,
            .rhythmicGate(multiplier: 3, mask: 0b101)
        )
        XCTAssertEqual(
            preview.patterns[0].rows[1].cells[0].effect,
            .rhythmicGate(multiplier: 3, mask: 0b010)
        )
        XCTAssertEqual(preview.groove, [6, 7])
        XCTAssertEqual(preview.instruments, [instrument])
    }

    func testRecipeReportsEffectConflictWithoutMutatingSong() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[2].cells[0] = PatternCell(effect: EffectCommand(code: "A", argument: 0x02))
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))
        let original = song

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .arpeggioToNextNote(.major),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceMatchingCommand
        )) { error in
            XCTAssertEqual(error as? PatternCompositionToolError, .occupiedEffect(row: 2, channel: 0))
        }
        XCTAssertEqual(song, original)
    }

    func testArpeggioReplacesMatchingCommandAndPreservesCellContent() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 2, volume: 40)
        song.patterns[0].rows[2].cells[0] = PatternCell(
            instrument: 3,
            volume: 24,
            effect: EffectCommand(code: "0", argument: 0x37)
        )
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))

        let plan = try PatternCompositionTools.plan(
            .arpeggioToNextNote(.major),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceMatchingCommand
        )

        let changedCell = try XCTUnwrap(plan.edits.first { $0.row == 2 }?.replacementCell)
        XCTAssertEqual(changedCell.effect, EffectCommand(code: "0", argument: 0x47))
        XCTAssertEqual(changedCell.instrument, 3)
        XCTAssertEqual(changedCell.volume, 24)
    }

    func testIdenticalArpeggioProducesIdempotentEmptyPlan() throws {
        var song = PaulincheSong()
        for row in 0..<4 {
            song.patterns[0].rows[row].cells[0].effect = EffectCommand(code: "0", argument: 0x47)
        }
        song.patterns[0].rows[0].cells[0].note = Note(.c, octave: 3)
        song.patterns[0].rows[4].cells[0].note = Note(.g, octave: 3)

        let plan = try PatternCompositionTools.plan(
            .arpeggioToNextNote(.major),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertTrue(plan.edits.isEmpty)
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
    }

    func testReplaceAllPolicyReplacesForeignEffect() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[2].cells[0] = PatternCell(
            volume: 32,
            effect: EffectCommand(code: "A", argument: 0x02)
        )
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))

        let plan = try PatternCompositionTools.plan(
            .arpeggioToNextNote(.major),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceAll
        )

        let changedCell = try XCTUnwrap(plan.edits.first { $0.row == 2 }?.replacementCell)
        XCTAssertEqual(changedCell.effect, EffectCommand(code: "0", argument: 0x47))
        XCTAssertEqual(changedCell.volume, 32)
    }

    func testCrescendoMovesSelectionEndNoteToStartAndRaisesVolume() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[2].cells[1].effect = EffectCommand(code: "4", argument: 0x24)
        song.patterns[0].rows[5].cells[1] = PatternCell(
            note: Note(.g, octave: 4),
            instrument: 3,
            volume: 48,
            effect: EffectCommand(code: "7", argument: 0x35),
            amigaPeriod: 214
        )

        let plan = try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: PatternTimelineLocation(order: 0, row: 3, channel: 1, patternID: 0),
            scope: .selectedRows(2..<6),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertEqual(plan.source.note, Note(.g, octave: 4))
        XCTAssertEqual(plan.destination?.location.row, 5)
        XCTAssertEqual(plan.edits.map(\.row), [2, 3, 4, 5])
        XCTAssertEqual(plan.edits.map(\.replacementCell.volume), [0, 16, 32, 48])
        XCTAssertEqual(plan.edits[0].replacementCell.note, Note(.g, octave: 4))
        XCTAssertEqual(plan.edits[0].replacementCell.instrument, 3)
        XCTAssertEqual(plan.edits[0].replacementCell.amigaPeriod, 214)
        XCTAssertEqual(plan.edits[0].replacementCell.effect, EffectCommand(code: "4", argument: 0x24))
        XCTAssertNil(plan.edits[3].replacementCell.note)
        XCTAssertNil(plan.edits[3].replacementCell.instrument)
        XCTAssertNil(plan.edits[3].replacementCell.amigaPeriod)
        XCTAssertEqual(plan.edits[3].replacementCell.effect, EffectCommand(code: "7", argument: 0x35))

        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[2].cells[1].note, Note(.g, octave: 4))
        XCTAssertNil(song.patterns[0].rows[5].cells[1].note)
    }

    func testCrescendoWithoutSelectionUsesNextNote() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[8].cells[0] = PatternCell(
            note: Note(.e, octave: 4),
            instrument: 2,
            volume: 40
        )

        let plan = try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: PatternTimelineLocation(order: 0, row: 3, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertEqual(plan.scope, .toNextNote)
        XCTAssertEqual(plan.destination?.location.row, 8)
        XCTAssertEqual(plan.edits.map(\.row), [3, 4, 5, 6, 7, 8])
        XCTAssertEqual(plan.edits.map(\.replacementCell.volume), [0, 8, 16, 24, 32, 40])
        XCTAssertEqual(plan.edits.first?.replacementCell.note, Note(.e, octave: 4))
        XCTAssertNil(plan.edits.last?.replacementCell.note)
    }

    func testCrescendoRejectsSelectionWithoutEndNoteOrWithEarlierNote() {
        var song = PaulincheSong()
        let source = PatternTimelineLocation(order: 0, row: 3, channel: 0, patternID: 0)

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: source,
            scope: .selectedRows(2..<6)
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .selectionEndHasNoNote(row: 5, channel: 0)
            )
        }

        song.patterns[0].rows[4].cells[0].note = Note(.c, octave: 4)
        song.patterns[0].rows[5].cells[0].note = Note(.g, octave: 4)
        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: source,
            scope: .selectedRows(2..<6)
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedNote(row: 4, channel: 0)
            )
        }

        song.patterns[0].rows[4].cells[0].note = nil
        song.patterns[0].rows[4].cells[0].instrument = 1
        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: source,
            scope: .selectedRows(2..<6)
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedInstrument(row: 4, channel: 0)
            )
        }
    }

    func testCrescendoVolumeConflictCanBeExplicitlyReplaced() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[3].cells[0].volume = 7
        song.patterns[0].rows[5].cells[0] = PatternCell(note: Note(.a, octave: 3), volume: 48)
        let source = PatternTimelineLocation(order: 0, row: 2, channel: 0, patternID: 0)

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: source,
            scope: .selectedRows(2..<6),
            effectConflictPolicy: .replaceMatchingCommand
        )) { error in
            XCTAssertEqual(error as? PatternCompositionToolError, .occupiedVolume(row: 3, channel: 0))
        }

        let plan = try PatternCompositionTools.plan(
            .crescendo,
            in: song,
            from: source,
            scope: .selectedRows(2..<6),
            effectConflictPolicy: .replaceAll
        )
        XCTAssertEqual(plan.edits.first { $0.row == 3 }?.replacementCell.volume, 16)
    }

    func testNativeNoteOffUsesSynthReleaseAtClickedEmptyRow() throws {
        var wavetable = WavetableEditor.generatedInstrument(name: "Release", waveform: .pulse)
        wavetable.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true,
            attack: 0,
            decay: 0,
            sustain: 1,
            release: 0.2
        )
        var song = PaulincheSong(instruments: [.wavetable(wavetable)])
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 64
        )

        let plan = try PatternCompositionTools.plan(
            .nativeNoteOff(decrescendo: false),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertEqual(plan.edits.map(\.row), [4])
        XCTAssertEqual(plan.edits[0].replacementCell.effect, EffectCommand(code: "I", argument: 10))
    }

    func testNativeNoteOffCanDecrescendoAcrossSelection() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[1] = PatternCell(
            note: Note(.c, octave: 3),
            volume: 64
        )

        let plan = try PatternCompositionTools.plan(
            .nativeNoteOff(decrescendo: true),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 3, channel: 1, patternID: 0),
            scope: .selectedRows(2..<6),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertEqual(plan.edits.map(\.row), [2, 3, 4, 5])
        XCTAssertEqual(plan.edits.prefix(3).map(\.replacementCell.volume), [48, 32, 16])
        XCTAssertEqual(plan.edits.last?.replacementCell.effect, EffectCommand(code: "I", argument: 4))
    }

    func testNativeNoteOffDecrescendoAppliesAcrossSelectedChannels() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 3),
            volume: 64
        )
        song.patterns[0].rows[1].cells[1] = PatternCell(
            note: Note(.g, octave: 3),
            volume: 32
        )

        let plan = try PatternCompositionTools.planNativeNoteOffSelection(
            decrescendo: true,
            in: song,
            at: 0,
            selection: PatternEventSelection(
                anchorRow: 2,
                headRow: 6,
                channelScope: .channels(anchor: 0, head: 2)
            ),
            effectConflictPolicy: .replaceMatchingCommand
        )

        XCTAssertEqual(Set(plan.edits.map(\.channel)), Set([0, 1]))
        XCTAssertEqual(plan.edits.filter { $0.channel == 0 }.map(\.row), [2, 3, 4, 5])
        XCTAssertEqual(plan.edits.filter { $0.channel == 1 }.map(\.row), [2, 3, 4, 5])
        XCTAssertEqual(
            plan.edits.filter { $0.channel == 0 }.prefix(3).map(\.replacementCell.volume),
            [48, 32, 16]
        )
        XCTAssertEqual(
            plan.edits.filter { $0.channel == 1 }.prefix(3).map(\.replacementCell.volume),
            [24, 16, 8]
        )
        XCTAssertEqual(
            plan.edits.filter { $0.row == 5 }.map(\.replacementCell.effect),
            [
                EffectCommand(code: "I", argument: 4),
                EffectCommand(code: "I", argument: 4),
            ]
        )
    }

    func testNativeNoteOffDecrescendoReportsConflictInAnySelectedChannel() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[0].cells[1] = PatternCell(note: Note(.e, octave: 3))
        song.patterns[0].rows[5].cells[1].effect = EffectCommand(code: "A", argument: 1)

        XCTAssertThrowsError(try PatternCompositionTools.planNativeNoteOffSelection(
            decrescendo: true,
            in: song,
            at: 0,
            selection: PatternEventSelection(
                anchorRow: 2,
                headRow: 6,
                channelScope: .channels(anchor: 0, head: 1)
            ),
            effectConflictPolicy: .replaceMatchingCommand
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedEffect(row: 5, channel: 1)
            )
        }
    }

    func testNativeNoteOffReportsEffectConflictAtSelectionEnd() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[5].cells[0].effect = EffectCommand(code: "A", argument: 1)

        XCTAssertThrowsError(try PatternCompositionTools.plan(
            .nativeNoteOff(decrescendo: false),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 3, channel: 0, patternID: 0),
            scope: .selectedRows(2..<6),
            effectConflictPolicy: .replaceMatchingCommand
        )) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .occupiedEffect(row: 5, channel: 0)
            )
        }
    }

    func testDelayInsertsFadingPatternLocalRepeatsWithEffectiveInstrument() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(instrument: 2, volume: 64)
        let sourceNote = Note(.c, octave: 3)
        song.patterns[0].rows[4].cells[0] = PatternCell(
            note: sourceNote,
            effect: EffectCommand(code: "4", argument: 0x35)
        )

        let plan = try PatternCompositionTools.planDelay(
            PatternDelaySettings(timing: .eighth, repeatCount: 3, feedbackPercent: 50),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.edits.map(\.row), [6, 8, 10])
        XCTAssertEqual(plan.edits.map(\.replacementCell.volume), [32, 16, 8])
        XCTAssertEqual(plan.edits.map(\.replacementCell.instrument), [2, 2, 2])
        XCTAssertTrue(plan.edits.allSatisfy { $0.replacementCell.note == sourceNote })
        XCTAssertTrue(plan.edits.allSatisfy { $0.replacementCell.effect == nil })
        XCTAssertEqual(
            plan.delayReport,
            PatternDelayReport(sourceCount: 1, insertedCount: 3, occupiedCount: 0, clippedCount: 0)
        )
    }

    func testDelayUsesEverySelectedNoteAsSourceAcrossChannels() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[1].cells[1] = PatternCell(note: Note(.g, octave: 3), instrument: 1)
        let selection = PatternEventSelection(
            anchorRow: 0,
            headRow: 2,
            channelScope: .channels(anchor: 0, head: 1)
        )

        let plan = try PatternCompositionTools.planDelay(
            PatternDelaySettings(timing: .eighth, repeatCount: 2, feedbackPercent: 75),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0),
            selection: selection
        )

        XCTAssertEqual(plan.scope, .selectedRows(0..<2))
        XCTAssertEqual(plan.edits.map { [$0.row, $0.channel] }, [[2, 0], [4, 0], [3, 1], [5, 1]])
        XCTAssertEqual(plan.delayReport?.sourceCount, 2)
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[4].cells[0].note, Note(.c, octave: 3))
        XCTAssertEqual(song.patterns[0].rows[5].cells[1].note, Note(.g, octave: 3))
    }

    func testDelaySkipsOccupiedAndOutOfPatternTargetsWithoutOverwriting() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[58].cells[0] = PatternCell(note: Note(.a, octave: 3), volume: 64)
        let occupied = PatternCell(effect: EffectCommand(code: "A", argument: 1))
        song.patterns[0].rows[60].cells[0] = occupied

        let plan = try PatternCompositionTools.planDelay(
            PatternDelaySettings(timing: .eighth, repeatCount: 4, feedbackPercent: 50),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 58, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.edits.map(\.row), [62])
        XCTAssertEqual(
            plan.delayReport,
            PatternDelayReport(sourceCount: 1, insertedCount: 1, occupiedCount: 1, clippedCount: 2)
        )
        XCTAssertTrue(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertEqual(song.patterns[0].rows[60].cells[0], occupied)
    }

    func testDelayTripletOffsetsDoNotAccumulateRoundingDrift() {
        XCTAssertEqual(
            (1...8).map { PatternDelayTiming.eighthTriplet.rowOffset(forRepeat: $0) },
            [1, 3, 4, 5, 7, 8, 9, 11]
        )
        XCTAssertEqual(
            (1...6).map { PatternDelayTiming.dottedSixteenth.rowOffset(forRepeat: $0) },
            [2, 3, 5, 6, 8, 9]
        )
    }

    func testDelayApplyIsAtomicWhenAPlannedTargetChanges() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        let plan = try PatternCompositionTools.planDelay(
            PatternDelaySettings(timing: .eighth, repeatCount: 2, feedbackPercent: 50),
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0, channel: 0, patternID: 0)
        )
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))

        XCTAssertFalse(PatternCompositionTools.apply(plan, to: &song))
        XCTAssertTrue(song.patterns[0].rows[2].cells[0].isEmpty)
        XCTAssertEqual(song.patterns[0].rows[4].cells[0].note, Note(.g, octave: 3))
    }

    func testSearchFindsNextArrangementOccurrenceButPlanRequiresBoundaryDecision() {
        var song = PaulincheSong()
        song.patterns.append(Pattern(id: 1, rowCount: 64, channelCount: 4))
        song.orders.append(OrderEntry(patternID: 1))
        song.patterns[0].rows[63].cells[2] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[1].rows[3].cells[2] = PatternCell(note: Note(.g, octave: 4))
        let source = PatternTimelineLocation(order: 0, row: 63, channel: 2, patternID: 0)

        let next = PatternCompositionTools.nextNote(in: song, after: source)
        XCTAssertEqual(next?.location, PatternTimelineLocation(order: 1, row: 3, channel: 2, patternID: 1))

        XCTAssertThrowsError(try PatternCompositionTools.plan(.glideToNextNote(arrival: .legato), in: song, from: source)) { error in
            XCTAssertEqual(
                error as? PatternCompositionToolError,
                .nextNoteRequiresArrangementDecision(PatternTimelineLocation(order: 1, row: 3, channel: 2, patternID: 1))
            )
        }
    }

    func testSearchRepresentsRepeatedOrderIterationExplicitly() {
        var song = PaulincheSong()
        song.orders[0].repeatCount = 2
        song.patterns[0].rows[8].cells[0] = PatternCell(note: Note(.a, octave: 3))
        let source = PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)

        let next = PatternCompositionTools.nextNote(in: song, after: source)

        XCTAssertEqual(next?.location.order, 0)
        XCTAssertEqual(next?.location.orderIteration, 1)
        XCTAssertEqual(next?.location.row, 8)
    }

    private func assertPreciseGlide(
        _ effect: EffectCommand?,
        argument: UInt8,
        rate: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let effect else {
            XCTFail("Expected a precise glide effect", file: file, line: line)
            return
        }
        XCTAssertEqual(effect.code, EffectCommand.preciseTonePortamentoCode, file: file, line: line)
        XCTAssertEqual(effect.argument, argument, file: file, line: line)
        XCTAssertEqual(effect.exactTonePortamentoRate ?? 0, rate, accuracy: 0.000_001, file: file, line: line)
    }
}
