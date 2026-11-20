import XCTest
@testable import PaulincheCore
@testable import PaulincheEngine

final class MetronomeBeatTests: XCTestCase {
    private func clickOnsets(_ song: PaulincheSong, seconds: Double, sampleRate: Double = 44_100) -> [Int] {
        let renderer = RealtimeSongRenderer(song: song, sampleRate: sampleRate)
        renderer.isMetronomeEnabled = true
        var onsets: [Int] = []
        var silentFrames = 1_000
        for frame in 0..<Int(seconds * sampleRate) {
            _ = renderer.renderStereoOne()
            if abs(renderer.nextMetronomeSample()) > 0 || frame == onsets.last.map({ $0 + 1 }) {
                if silentFrames > 100 { onsets.append(frame) }
                silentFrames = 0
            } else {
                silentFrames = min(1_000, silentFrames + 1)
            }
        }
        return onsets
    }

    // Onsets are found as the first non-zero click sample, which can land one
    // frame after the row start, so the spacing comparisons allow one frame.
    private func assertSpacing(_ onsets: [Int], _ expected: [Int], file: StaticString = #filePath, line: UInt = #line) {
        let spacing = zip(onsets.dropFirst(), onsets).map { $0 - $1 }
        XCTAssertEqual(spacing.count, expected.count, file: file, line: line)
        for (actual, wanted) in zip(spacing, expected) {
            XCTAssertLessThanOrEqual(abs(actual - wanted), 1, "\(spacing)", file: file, line: line)
        }
    }

    func testClicksFollowSpeedNotTheTempoNumber() {
        let song = PaulincheSong(tempo: 125, speed: 5)
        let onsets = clickOnsets(song, seconds: 2)

        XCTAssertEqual(MetronomeBeat.seconds(of: song), 0.4, accuracy: 1e-9)
        XCTAssertEqual(onsets.count, 5)
        assertSpacing(onsets, Array(repeating: 17_640, count: 4))
    }

    func testClicksStayOnTheBeatRowsUnderGrooveAndSpeedChanges() {
        var grooved = PaulincheSong(tempo: 125, speed: 5, groove: [6, 4])
        grooved.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        let grooveOnsets = clickOnsets(grooved, seconds: 2)
        assertSpacing(grooveOnsets, Array(repeating: 17_640, count: 4))

        var changing = PaulincheSong(tempo: 125, speed: 6)
        changing.patterns[0].rows[4].cells[0] = PatternCell(effect: EffectCommand(code: "F", argument: 3))
        let onsets = clickOnsets(changing, seconds: 1.5)
        assertSpacing(Array(onsets.prefix(3)), [21_168, 10_584])
    }

    func testCountInUsesTheSongBeat() {
        let countIn = RealtimeCountInRenderer(
            sampleRate: 1_000,
            beatSeconds: MetronomeBeat.seconds(of: PaulincheSong(tempo: 125, speed: 5)),
            beats: 4
        )
        var frames = 0
        while countIn.nextSample() != nil { frames += 1 }
        XCTAssertEqual(frames, 1_600)
    }
}
