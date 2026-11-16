import XCTest
@testable import PaulincheCore

final class PatternContinuationToolsTests: XCTestCase {
    func testSinglePhraseFallsBackToAlignedPhraseRepeat() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 1)
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.e, octave: 3))
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .repeatedPhrase)
        XCTAssertEqual(plan.analysis.phraseLength, 8)
        XCTAssertEqual(plan.targetRows, 8..<song.patterns[0].rows.count)
        XCTAssertEqual(Array(plan.edits.prefix(3)).map(\.row), [8, 10, 12])
        XCTAssertEqual(Array(plan.edits.prefix(3)).map(\.replacementCell.note), [
            Note(.c, octave: 3),
            Note(.e, octave: 3),
            Note(.g, octave: 3),
        ])
        XCTAssertEqual(plan.edits.first?.replacementCell.instrument, 1)
    }

    func testRepeatedRhythmAndMelodyDetectsShortestStableCycle() throws {
        var song = PaulincheSong()
        for base in [0, 4] {
            song.patterns[0].rows[base].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
            song.patterns[0].rows[base + 2].cells[0] = PatternCell(note: Note(.e, octave: 3))
        }

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .matchedCycle)
        XCTAssertEqual(plan.analysis.phraseLength, 4)
        XCTAssertEqual(plan.analysis.pitchDelta, 0)
        XCTAssertEqual(Array(plan.edits.prefix(2)).map(\.row), [8, 10])
        XCTAssertEqual(
            Array(plan.edits.prefix(2)).map(\.replacementCell.note),
            [Note(.c, octave: 3), Note(.e, octave: 3)]
        )
    }

    func testTransposedMotifContinuesPhraseProgression() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0)
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.e, octave: 3))
        song.patterns[0].rows[4].cells[0] = PatternCell(
            note: Note(.d, octave: 3),
            instrument: 0,
            amigaPeriod: 421
        )
        song.patterns[0].rows[6].cells[0] = PatternCell(note: Note(.fSharp, octave: 3))

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 8, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .transposedCycle)
        XCTAssertEqual(plan.analysis.phraseLength, 4)
        XCTAssertEqual(plan.analysis.pitchDelta, 2)
        XCTAssertEqual(
            Array(plan.edits.prefix(2)).map(\.replacementCell.note),
            [Note(.e, octave: 3), Note(.gSharp, octave: 3)]
        )
        XCTAssertNil(plan.edits.first?.replacementCell.amigaPeriod)
    }

    func testPartialRepeatedSuffixPredictsRestOfCycle() throws {
        var song = PaulincheSong()
        let notes = [
            Note(.c, octave: 3),
            Note(.d, octave: 3),
            Note(.e, octave: 3),
            Note(.c, octave: 3),
            Note(.d, octave: 3),
        ]
        for (row, note) in notes.enumerated() {
            song.patterns[0].rows[row].cells[0] = PatternCell(note: note)
        }

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 5, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .matchedCycle)
        XCTAssertEqual(plan.analysis.phraseLength, 3)
        XCTAssertEqual(Array(plan.edits.prefix(3)).map(\.replacementCell.note), [
            Note(.e, octave: 3),
            Note(.c, octave: 3),
            Note(.d, octave: 3),
        ])
    }

    func testContinuationPreservesInstrumentChangesAndNormalizesSafeEffectMemory() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(
            note: Note(.c, octave: 3),
            instrument: 1,
            effect: EffectCommand(code: "4", argument: 0x35)
        )
        song.patterns[0].rows[1].cells[0] = PatternCell(
            note: Note(.d, octave: 3),
            instrument: 2,
            volume: 32,
            effect: EffectCommand(code: "4", argument: 0)
        )
        song.patterns[0].rows[2].cells[0] = PatternCell(
            note: Note(.f, octave: 3),
            instrument: 1,
            effect: EffectCommand(code: "B", argument: 1)
        )
        song.patterns[0].rows[3].cells[0] = PatternCell(note: Note(.c, octave: 4))

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .repeatedPhrase)
        XCTAssertEqual(plan.analysis.droppedEffectCount, 15)
        XCTAssertEqual(plan.edits[0].replacementCell.instrument, 1)
        XCTAssertEqual(plan.edits[1].replacementCell.instrument, 2)
        XCTAssertEqual(plan.edits[1].replacementCell.volume, 32)
        XCTAssertEqual(plan.edits[1].replacementCell.effect, EffectCommand(code: "4", argument: 0x35))
        XCTAssertNil(plan.edits[2].replacementCell.effect)
    }

    func testExplicitTargetRepeatsAndTransposesEachDetectedCycle() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[2].cells[0] = PatternCell(note: Note(.d, octave: 3))

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0),
            targetRows: 4..<10
        )

        XCTAssertEqual(plan.analysis.phraseLength, 2)
        XCTAssertEqual(plan.analysis.pitchDelta, 2)
        XCTAssertEqual(plan.edits.map(\.replacementCell.note), [
            Note(.e, octave: 3),
            Note(.fSharp, octave: 3),
            Note(.gSharp, octave: 3),
        ])
    }

    func testContinuationCanReadPreviousArrangementPosition() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[48].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 2)
        song.patterns[0].rows[52].cells[0] = PatternCell(note: Note(.g, octave: 3))
        song.patterns.append(Pattern(id: 1))
        song.orders.append(OrderEntry(patternID: 1))

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 1, row: 0, channel: 0, patternID: 1)
        )

        XCTAssertEqual(plan.analysis.strategy, .repeatedPhrase)
        XCTAssertEqual(plan.analysis.phraseLength, 16)
        XCTAssertEqual(Array(plan.edits.prefix(2)).map(\.row), [0, 4])
        XCTAssertEqual(
            Array(plan.edits.prefix(2)).map(\.replacementCell.note),
            [Note(.c, octave: 3), Note(.g, octave: 3)]
        )
    }

    func testFundamentalEightRowRhythmContinuesThroughPatternEnd() throws {
        var song = PaulincheSong()
        song.patterns[0].setRowCount(128, channelCount: song.channelCount)
        let notesByOffset: [Int: Note] = [
            1: Note(.e, octave: 2),
            2: Note(.e, octave: 2),
            3: Note(.e, octave: 3),
            4: Note(.e, octave: 3),
            5: Note(.e, octave: 2),
            7: Note(.e, octave: 2),
        ]
        for cycleStart in stride(from: 0, through: 88, by: 8) {
            for (offset, note) in notesByOffset {
                song.patterns[0].rows[cycleStart + offset].cells[3] = PatternCell(
                    note: note,
                    instrument: 13
                )
            }
        }

        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 0x60, channel: 3, patternID: 0)
        )

        XCTAssertEqual(plan.analysis.strategy, .matchedCycle)
        XCTAssertEqual(plan.analysis.phraseLength, 8)
        XCTAssertEqual(plan.targetRows, 0x60..<0x80)
        XCTAssertEqual(plan.edits.map(\.row), [
            0x61, 0x62, 0x63, 0x64, 0x65, 0x67,
            0x69, 0x6A, 0x6B, 0x6C, 0x6D, 0x6F,
            0x71, 0x72, 0x73, 0x74, 0x75, 0x77,
            0x79, 0x7A, 0x7B, 0x7C, 0x7D, 0x7F,
        ])
    }

    func testOccupiedTargetRejectsWholePlanWithoutMutation() {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.g, octave: 3))
        let original = song

        XCTAssertThrowsError(try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0)
        )) { error in
            XCTAssertEqual(error as? PatternContinuationToolError, .occupiedTarget(row: 4, channel: 0))
        }
        XCTAssertEqual(song, original)
    }

    func testApplyRejectsStalePlanAtomically() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3))
        let plan = try PatternContinuationTools.plan(
            in: song,
            from: PatternTimelineLocation(order: 0, row: 4, channel: 0, patternID: 0)
        )
        song.patterns[0].rows[4].cells[0] = PatternCell(note: Note(.a, octave: 3))
        let staleSong = song

        XCTAssertFalse(PatternContinuationTools.apply(plan, to: &song))
        XCTAssertEqual(song, staleSong)
    }
}
