import XCTest
@testable import PaulincheCore

final class ArrangerTests: XCTestCase {
    func testAppendEmptyPatternAddsPatternAndOrderEntry() {
        var song = PaulincheSong()

        let id = Arranger.appendEmptyPattern(afterOrder: 0, in: &song)

        XCTAssertEqual(id, 1)
        XCTAssertEqual(song.patterns.map(\.id), [0, 1])
        XCTAssertEqual(song.orders.map(\.patternID), [0, 1])
    }

    func testDuplicatePatternInsertsCopyBehindSourceOrder() throws {
        var song = PaulincheSong()
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.a, octave: 3))

        let id = try XCTUnwrap(Arranger.duplicatePatternReferencedByOrder(at: 0, in: &song))

        XCTAssertEqual(id, 1)
        // Source order unchanged; the copy is a new order entry directly behind it.
        XCTAssertEqual(song.orders.map(\.patternID), [0, 1])
        XCTAssertEqual(song.patterns[1].rows[0].cells[0].note, Note(.a, octave: 3))
    }

    func testDuplicatePatternFillsFreedSlot() throws {
        var song = PaulincheSong()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &song)  // pattern 1
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &song)  // pattern 2
        song.patterns.removeAll { $0.id == 1 }                     // free slot 1

        let id = try XCTUnwrap(Arranger.duplicatePatternReferencedByOrder(at: 0, in: &song))

        XCTAssertEqual(id, 1)  // reuses the freed slot, not max+1
    }
}
