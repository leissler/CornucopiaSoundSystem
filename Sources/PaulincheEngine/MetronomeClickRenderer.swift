import Foundation

/// Sample-clock metronome shared by the standalone metronome engine and the
/// realtime transport count-in. Keeping the click on the render clock lets a
/// count-in hand off to song audio on an exact sample boundary.
struct MetronomeClickRenderer {
    private let sampleRate: Double
    private let beatsPerBar: Int
    private let clickLengthFrames: Int
    private var tempo: Int
    private var frameCounter: Int64
    private var clickFrame: Int
    private var clickFrequency: Double = 1_250

    init(
        sampleRate: Double,
        tempo: Int,
        beatsPerBar: Int = 4,
        phaseSeconds: Double = 0
    ) {
        self.sampleRate = sampleRate
        self.tempo = max(20, min(300, tempo))
        self.beatsPerBar = max(1, beatsPerBar)
        self.clickLengthFrames = max(1, Int(sampleRate * 0.018))
        self.frameCounter = Int64(max(0, phaseSeconds) * sampleRate)
        self.clickFrame = clickLengthFrames
    }

    mutating func nextSample() -> Float {
        let framesPerBeat = max(1, Int64((60.0 / Double(tempo)) * sampleRate))
        if frameCounter % framesPerBeat == 0 {
            let beatIndex = (frameCounter / framesPerBeat) % Int64(beatsPerBar)
            clickFrame = 0
            clickFrequency = beatIndex == 0 ? 1_650 : 1_150
        }

        defer { frameCounter += 1 }
        guard clickFrame < clickLengthFrames else { return 0 }

        let phase = Double(clickFrame) / sampleRate * clickFrequency * 2 * .pi
        let envelope = exp(-Double(clickFrame) / max(1, Double(clickLengthFrames) * 0.28))
        clickFrame += 1
        return Float(sin(phase) * envelope * 0.16)
    }
}

/// Audio-thread-owned finite metronome span. `nextSample()` becomes nil on the
/// exact sample where the song renderer should take over.
final class RealtimeCountInRenderer: @unchecked Sendable {
    private var metronome: MetronomeClickRenderer
    private var remainingFrames: Int64

    init(sampleRate: Double, tempo: Int, beats: Int, beatsPerBar: Int = 4) {
        metronome = MetronomeClickRenderer(
            sampleRate: sampleRate,
            tempo: tempo,
            beatsPerBar: beatsPerBar
        )
        remainingFrames = max(
            0,
            Int64((Double(max(0, beats)) * 60.0 / Double(max(20, min(300, tempo))) * sampleRate).rounded())
        )
    }

    var isActive: Bool { remainingFrames > 0 }

    func nextSample() -> Float? {
        guard remainingFrames > 0 else { return nil }
        remainingFrames -= 1
        return metronome.nextSample()
    }
}
