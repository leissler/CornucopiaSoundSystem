import XCTest
import PaulincheCore
@testable import PaulincheEngine

final class PlaybackTimelineTests: XCTestCase {
    func testBuildsTimelineAcrossOrders() {
        var song = PaulincheSong()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &song)

        let timeline = PlaybackTimelineBuilder.build(song: song)

        XCTAssertEqual(timeline.first?.order, 0)
        XCTAssertEqual(timeline.first?.row, 0)
        XCTAssertEqual(timeline[64].order, 1)
        XCTAssertEqual(timeline[64].row, 0)
    }

    func testTimelineRepeatsOrderPerRepeatCount() {
        var song = PaulincheSong()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &song)
        song.orders[0].repeatCount = 2
        let rowCount = song.patterns[0].rows.count

        let timeline = PlaybackTimelineBuilder.build(song: song)

        // Order 0 occupies two full pattern lengths before order 1 begins.
        XCTAssertEqual(timeline[rowCount].order, 0)
        XCTAssertEqual(timeline[2 * rowCount].order, 1)
    }

    func testFlowJumpsBreaksLoopsAndDelaysMatchRenderer() {
        var song = PaulincheSong(
            orders: [OrderEntry(patternID: 0), OrderEntry(patternID: 1), OrderEntry(patternID: 2)],
            patterns: [Pattern(id: 0, rowCount: 8), Pattern(id: 1, rowCount: 8), Pattern(id: 2, rowCount: 8)]
        )
        song.patterns[0].rows[0].cells[0].effect = EffectCommand(code: "E", argument: 0x60)
        song.patterns[0].rows[1].cells[0].effect = EffectCommand(code: "E", argument: 0x62)
        song.patterns[0].rows[2].cells[0].effect = EffectCommand(code: "E", argument: 0xE2)
        song.patterns[0].rows[3].cells[0].effect = EffectCommand(code: "B", argument: 2)
        song.patterns[0].rows[3].cells[1].effect = EffectCommand(code: "D", argument: 0x03)
        song.patterns[2].rows[4].cells[0].effect = EffectCommand(code: "F", argument: 150)
        let rate = 1_000.0
        let timeline = PlaybackTimelineBuilder.build(song: song, sampleRate: rate)
        XCTAssertEqual(Array(timeline.prefix(6).map(\.row)), [0, 1, 0, 1, 0, 1])
        XCTAssertFalse(timeline.contains { $0.order == 1 })
        XCTAssertEqual(timeline.first { $0.order == 2 }?.row, 3)
        let renderer = RealtimeSongRenderer(song: song, sampleRate: rate)
        for entry in timeline {
            XCTAssertEqual(renderer.position, PlaybackPosition(order: entry.order, row: entry.row))
            let frames = Int(((entry.endTime - entry.startTime) * rate).rounded())
            for _ in 0..<frames { _ = renderer.renderStereoOne() }
            XCTAssertEqual(renderer.referenceElapsedSeconds, entry.endTime, accuracy: 0.00001)
        }
        XCTAssertTrue(renderer.isFinished)
    }

    func testTransportLoopsResetReferenceClockButOrderRepeatsStayContinuous() {
        let song = PaulincheSong(
            orders: [OrderEntry(patternID: 0, repeatCount: 2)],
            patterns: [Pattern(id: 0, rowCount: 2)]
        )
        let renderer = RealtimeSongRenderer(song: song, sampleRate: 1_000, loopMode: .arrangement)
        _ = renderer.render(frames: 240)
        XCTAssertEqual(renderer.referenceElapsedSeconds, 0.24, accuracy: 0.00001)
        _ = renderer.render(frames: 240)
        XCTAssertEqual(renderer.referenceElapsedSeconds, 0, accuracy: 0.00001)
        let pattern = RealtimeSongRenderer(song: song, sampleRate: 1_000, startRow: 1, loopMode: .pattern)
        XCTAssertEqual(pattern.referenceOrigin, PlaybackPosition(order: 0, row: 1))
        _ = pattern.render(frames: 120)
        XCTAssertEqual(pattern.referenceElapsedSeconds, 0, accuracy: 0.00001)
        XCTAssertEqual(pattern.referenceOrigin, PlaybackPosition(order: 0, row: 0))
    }

    func testBackwardJumpIsBoundedByRequestedDuration() {
        var song = PaulincheSong(patterns: [Pattern(id: 0, rowCount: 2)])
        song.patterns[0].rows[1].cells[0].effect = EffectCommand(code: "B", argument: 0)
        let timeline = PlaybackTimelineBuilder.build(song: song, maxSeconds: 1)
        XCTAssertEqual(timeline.count, 9)
    }

    func testFindsEntryByPlaybackTime() {
        let song = PaulincheSong()
        let timeline = PlaybackTimelineBuilder.build(song: song)

        let entry = PlaybackTimelineBuilder.entry(at: 0.13, in: timeline)

        XCTAssertEqual(entry?.row, 1)
    }

    func testGrooveAlternatesRowDurations() {
        let song = PaulincheSong(tempo: 125, speed: 6, groove: [7, 5])
        let timeline = PlaybackTimelineBuilder.build(song: song)

        let evenRow = timeline[0].endTime - timeline[0].startTime
        let oddRow = timeline[1].endTime - timeline[1].startTime
        // At tempo 125 a tick is 20 ms, so 7 vs 5 ticks -> 140 ms vs 100 ms.
        XCTAssertEqual(evenRow, 0.140, accuracy: 1e-6)
        XCTAssertEqual(oddRow, 0.100, accuracy: 1e-6)
        // Two rows average speed 6 -> 240 ms, same as flat speed 6.
        XCTAssertEqual(evenRow + oddRow, 0.240, accuracy: 1e-6)
    }

    func testGroovePhaseIsConsistentAcrossRows() {
        let song = PaulincheSong(tempo: 125, speed: 6, groove: [7, 5])
        let timeline = PlaybackTimelineBuilder.build(song: song)

        for row in 0..<8 {
            let duration = timeline[row].endTime - timeline[row].startTime
            let expected = (row % 2 == 0) ? 0.140 : 0.100
            XCTAssertEqual(duration, expected, accuracy: 1e-6, "row \(row)")
        }
    }

    func testGrooveTimelineStaysPALLockedAtNonDefaultTempo() {
        let song = PaulincheSong(tempo: 138, speed: 6, groove: [6, 5, 6, 7])
        let timeline = PlaybackTimelineBuilder.build(song: song)

        let cycleDuration = timeline[3].endTime - timeline[0].startTime
        XCTAssertEqual(cycleDuration, 24.0 / PlaybackTiming.palFrameRate, accuracy: 1e-9)
    }
}
