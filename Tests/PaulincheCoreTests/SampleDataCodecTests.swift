import XCTest
@testable import PaulincheCore

final class SampleDataCodecTests: XCTestCase {
    func testProjectCodecPreservesSampleFrames() throws {
        let sample = SampleInstrument(
            name: "Tiny",
            metadata: SampleMetadata(frameCount: 3, sampleRate: 44_100, channelCount: 1),
            frames: [0, 0.5, -0.5],
            rootNote: Note(.a, octave: 4),
            fineTuneCents: -7,
            outputLevel: 0.42,
            startOffsetFrame: 1,
            loop: SampleLoop(startFrame: 1, endFrame: 3),
            variance: InstrumentVariance(pitchCents: 9, startOffsetFrames: 2, volumePercent: 13)
        )
        var song = PaulincheSong(title: "Samples")
        song.instruments.append(.sample(sample))

        let decoded = try PaulincheProjectCodec.decode(PaulincheProjectCodec.encode(song))

        XCTAssertEqual(decoded, song)
    }

    func testSampleInstrumentDecodesOlderPayloadWithFullOutputLevel() throws {
        let data = Data("""
        {
          "id": "00000000-0000-0000-0000-000000000001",
          "name": "Old Sample",
          "metadata": {"frameCount": 1, "sampleRate": 44100, "channelCount": 1},
          "frames": [1],
          "defaultVolume": 64,
          "finetune": 0,
          "fineTuneCents": 0,
          "startOffsetFrame": 0
        }
        """.utf8)

        let sample = try JSONDecoder().decode(SampleInstrument.self, from: data)

        XCTAssertEqual(sample.outputLevel, 1)
    }
}
