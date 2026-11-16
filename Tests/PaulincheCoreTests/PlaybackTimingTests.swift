import XCTest
@testable import PaulincheCore

final class PlaybackTimingTests: XCTestCase {
    func testDefaultTempoProducesFiftyHertzTick() {
        // ProTracker: tempo 125 -> 20 ms tick -> the PAL VBlank rate.
        XCTAssertEqual(PlaybackTiming.hostTickSeconds(tempo: 125), 0.02, accuracy: 1e-9)
    }

    func testHostRowSecondsScalesWithSpeed() {
        let one = PlaybackTiming.hostRowSeconds(tempo: 125, speed: 3)
        let two = PlaybackTiming.hostRowSeconds(tempo: 125, speed: 6)
        XCTAssertEqual(two, one * 2, accuracy: 1e-9)
    }

    func testOCSRowRateIgnoresTempo() {
        let slow = PlaybackTiming.ocsRowsPerSecond(speed: 6)
        let fast = PlaybackTiming.ocsRowsPerSecond(speed: 6, frameRate: PlaybackTiming.palFrameRate)
        XCTAssertEqual(slow, fast, accuracy: 1e-9)
        // 50 Hz / 6 ticks per row.
        XCTAssertEqual(slow, 50.0 / 6.0, accuracy: 1e-9)
    }

    func testOCSSpeedStepsAreCoarse() {
        // The user's premise: neighbouring speeds jump a lot at 4 rows/beat.
        let speed5 = PlaybackTiming.ocsBeatsPerMinute(speed: 5)
        let speed6 = PlaybackTiming.ocsBeatsPerMinute(speed: 6)
        let speed7 = PlaybackTiming.ocsBeatsPerMinute(speed: 7)
        XCTAssertEqual(speed6, 125, accuracy: 0.5)
        XCTAssertEqual(speed5, 150, accuracy: 0.5)
        XCTAssertEqual(speed7, 107.1, accuracy: 0.5)
        XCTAssertGreaterThan(speed5 - speed6, 20)
        XCTAssertGreaterThan(speed6 - speed7, 15)
    }

    func testTempoMatchingOCSSpeedUsesNearestWholeBPM() {
        XCTAssertEqual(PlaybackTiming.tempoMatchingOCSSpeed(speed: 5), 150)
        XCTAssertEqual(PlaybackTiming.tempoMatchingOCSSpeed(speed: 6), 125)
        XCTAssertEqual(PlaybackTiming.tempoMatchingOCSSpeed(speed: 7), 107)
    }

    func testClampsGuardAgainstDivisionByZero() {
        XCTAssertEqual(PlaybackTiming.ticksPerRow(speed: 0), 1)
        XCTAssertGreaterThan(PlaybackTiming.hostRowsPerSecond(tempo: 0, speed: 0), 0)
        XCTAssertGreaterThan(PlaybackTiming.ocsRowsPerSecond(speed: 0), 0)
    }

    func testEmptyGrooveFallsBackToSpeed() {
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: [], rowStreamIndex: 0), 6)
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: [], rowStreamIndex: 41), 6)
    }

    func testGrooveCyclesByRowStreamIndex() {
        let groove = [7, 5]
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: groove, rowStreamIndex: 0), 7)
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: groove, rowStreamIndex: 1), 5)
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: groove, rowStreamIndex: 2), 7)
        XCTAssertEqual(PlaybackTiming.effectiveTicksPerRow(baseSpeed: 6, groove: groove, rowStreamIndex: 3), 5)
    }

    func testIntermediateGrooveTempoLandsBetweenSpeeds() {
        // [6,7] averages 6.5 -> BPM between speed 6 (125) and speed 7 (107).
        let bpm = PlaybackTiming.ocsBeatsPerMinute(baseSpeed: 6, groove: [6, 7])
        let speed6 = PlaybackTiming.ocsBeatsPerMinute(speed: 6)
        let speed7 = PlaybackTiming.ocsBeatsPerMinute(speed: 7)
        XCTAssertLessThan(bpm, speed6)
        XCTAssertGreaterThan(bpm, speed7)
        XCTAssertEqual(PlaybackTiming.averageTicksPerRow(baseSpeed: 6, groove: [6, 7]), 6.5, accuracy: 1e-9)
    }

    func testSwingGrooveKeepsAverageTempo() {
        // [7,5] averages 6 -> same average tempo as flat speed 6, but swung.
        XCTAssertEqual(
            PlaybackTiming.ocsBeatsPerMinute(baseSpeed: 6, groove: [7, 5]),
            PlaybackTiming.ocsBeatsPerMinute(speed: 6),
            accuracy: 0.01
        )
    }

    func testGroovePlaybackUsesPALClockAndIgnoresHostTempo() {
        let at125 = PlaybackTiming.playbackRowSeconds(
            tempo: 125,
            baseSpeed: 6,
            groove: [6, 5, 6, 7],
            rowStreamIndex: 1
        )
        let at138 = PlaybackTiming.playbackRowSeconds(
            tempo: 138,
            baseSpeed: 6,
            groove: [6, 5, 6, 7],
            rowStreamIndex: 1
        )

        XCTAssertEqual(at125, 5.0 / PlaybackTiming.palFrameRate, accuracy: 1e-9)
        XCTAssertEqual(at138, at125, accuracy: 1e-9)
    }

    func testSanitizedGrooveClampsAndCollapsesSingletons() {
        XCTAssertEqual(PaulincheSong.sanitizedGroove([7, 5]), [7, 5])
        XCTAssertEqual(PaulincheSong.sanitizedGroove([99, 0]), [31, 1])
        XCTAssertEqual(PaulincheSong.sanitizedGroove([6]), [], "single step is just a speed")
        XCTAssertEqual(PaulincheSong.sanitizedGroove([]), [])
        XCTAssertEqual(PaulincheSong.sanitizedGroove(Array(repeating: 6, count: 40)).count, PaulincheConstants.maxGrooveLength)
    }
}
