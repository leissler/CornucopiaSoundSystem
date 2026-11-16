import XCTest
import PaulincheCore
import PaulincheIO
@testable import PaulincheEngine

/// Diagnostic harness: replays the exact keybed gesture from the 2026-08-04
/// bench log ("Chip Kick transient missing on some hits") through the real
/// audition engine in manual-rendering mode and prints per-hit transient
/// metrics. Not a regression yet — first establish whether the live voice
/// path reproduces the difference at all.
final class ChipKickTransientDiagnosis: XCTestCase {
    func testReplayBenchGesture() throws {
        let projectURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Data/wavetable-synth-demo.paulinche")
        let song = try ProjectStore.load(from: projectURL)
        let kick = song.instruments[11]

        let engine = InstrumentAuditionEngine(manualRenderingForTesting: true)
        let sampleRate = 44_100.0
        let d4 = Note(.d, octave: 4)
        let cSharp4 = Note(.cSharp, octave: 4)
        let dSharp4 = Note(.dSharp, octave: 4)

        // (ms offset, note, isOn) — verbatim from the flushed trace log.
        let events: [(Int, Note, Bool)] = [
            (0, d4, true), (279, d4, false),
            (472, dSharp4, true), (734, dSharp4, false),
            (945, d4, true), (1284, d4, false),
            (1397, d4, true), (1706, d4, false),
            (1877, d4, true), (2166, d4, false),
            (2362, d4, true), (2612, d4, false),
            (2879, d4, true), (3348, d4, false),
            (3454, cSharp4, true), (3724, cSharp4, false),
            (4110, d4, true), (4493, d4, false),
            (4919, cSharp4, true), (5180, cSharp4, false),
            (5600, d4, true), (6460, d4, false),
            (6764, cSharp4, true), (7266, cSharp4, false),
            (7830, d4, true), (8587, d4, false),
            (9122, cSharp4, true), (9600, cSharp4, false),
            (9987, d4, true), (10420, d4, false),
        ]
        var schedule: [Int: [(Note, Bool)]] = [:]
        for (ms, note, isOn) in events {
            schedule[Int(Double(ms) / 1000.0 * sampleRate), default: []].append((note, isOn))
        }

        let totalFrames = Int(11.5 * sampleRate)
        let rendered = engine.renderFramesForTesting(totalFrames) { frame in
            guard let actions = schedule[frame] else { return }
            for (note, isOn) in actions {
                if isOn {
                    try? engine.noteOn(note, velocity: 127, instrument: kick)
                } else {
                    engine.noteOff(note)
                }
            }
        }

        print("=== Chip Kick transient diagnosis ===")
        for (index, event) in events.enumerated() where event.2 {
            let start = Int(Double(event.0) / 1000.0 * sampleRate)
            let transient = rendered[start..<min(start + Int(0.04 * sampleRate), rendered.count)]
            let body = rendered[min(start + Int(0.04 * sampleRate), rendered.count)..<min(start + Int(0.16 * sampleRate), rendered.count)]
            let transientPeak = transient.map(abs).max() ?? 0
            let bodyPeak = body.map(abs).max() ?? 0
            var zeroCrossings = 0
            var previous: Float = 0
            for sample in transient {
                if (previous < 0) != (sample < 0) { zeroCrossings += 1 }
                previous = sample
            }
            let hit = index / 2 + 1
            print(String(format: "hit %2d @%5dms %@: transientPeak=%.4f zc=%3d bodyPeak=%.4f",
                         hit, event.0, "\(event.1.pitchClass)\(event.1.octave)", transientPeak, zeroCrossings, bodyPeak))
        }
    }
}
