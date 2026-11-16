import AVFoundation
import PaulincheCore
import XCTest
@testable import PaulincheIO

final class SampleImporterTests: XCTestCase {
    func testImportsMonoBufferIntoSampleInstrument() throws {
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, channels: 1, interleaved: false))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        buffer.frameLength = 4
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        samples[0] = -1
        samples[1] = -0.5
        samples[2] = 0.5
        samples[3] = 1

        let instrument = try SampleImporter.importSampleInstrument(from: buffer, name: "Kick")

        XCTAssertEqual(instrument.name, "Kick")
        XCTAssertEqual(instrument.metadata.frameCount, 4)
        XCTAssertEqual(instrument.metadata.sampleRate, 44_100)
        XCTAssertEqual(instrument.metadata.channelCount, 1)
        XCTAssertEqual(instrument.frames, [-1, -0.5, 0.5, 1])
    }

    func testEstimatesRootNoteForTonalBuffer() throws {
        let sampleRate = 44_100.0
        let frameCount = Int(sampleRate * 0.2)
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)))
        buffer.frameLength = AVAudioFrameCount(frameCount)
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        for frame in 0..<frameCount {
            let phase = (Double(frame) / sampleRate) * 440.0 * 2.0 * Double.pi
            samples[frame] = Float(sin(phase) * 0.7)
        }

        let instrument = try SampleImporter.importSampleInstrument(from: buffer, name: "A4")

        XCTAssertEqual(instrument.rootNote, Note(.a, octave: 4))
    }

    func testDetectsRootNoteForExistingSampleInstrument() {
        let sampleRate = 44_100.0
        let frameCount = Int(sampleRate * 0.2)
        let frames = (0..<frameCount).map { frame in
            let phase = (Double(frame) / sampleRate) * 261.63 * 2.0 * Double.pi
            return Float(sin(phase) * 0.7)
        }
        let instrument = SampleInstrument(
            name: "C4",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: sampleRate, channelCount: 1),
            frames: frames,
            rootNote: Note(.a, octave: 4)
        )

        XCTAssertEqual(SampleImporter.detectedRootNote(for: instrument), Note(.c, octave: 4))
    }

    func testDetectsRootNoteFromSampleNameBeforeAudioFallback() {
        let sampleRate = 44_100.0
        let frameCount = Int(sampleRate * 0.2)
        let frames = (0..<frameCount).map { frame in
            let phase = (Double(frame) / sampleRate) * 440.0 * 2.0 * Double.pi
            return Float(sin(phase) * 0.7)
        }
        let instrument = SampleInstrument(
            name: "80s Digital Bass ff A#-1",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: sampleRate, channelCount: 1),
            frames: frames,
            rootNote: Note(.c, octave: 4)
        )

        XCTAssertEqual(SampleImporter.detectedRootNote(for: instrument), Note(.aSharp, octave: -1))
    }

    func testDetectsLowerRootWhenHighPartialHasStrongerAutocorrelation() {
        let sampleRate = 44_100.0
        let frameCount = Int(sampleRate * 0.25)
        let frames = (0..<frameCount).map { frame in
            let time = Double(frame) / sampleRate
            let low = sin(time * 110.0 * 2.0 * Double.pi) * 0.10
            let high = sin(time * 1_297.0 * 2.0 * Double.pi) * 0.05
            return Float(low + high)
        }
        let instrument = SampleInstrument(
            name: "A2 Slice",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: sampleRate, channelCount: 1),
            frames: frames,
            rootNote: Note(.e, octave: 6)
        )

        XCTAssertEqual(SampleImporter.detectedRootNote(for: instrument), Note(.a, octave: 2))
    }

    func testImportsWAVSampleMetadata() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-smpl-\(UUID().uuidString)")
            .appendingPathExtension("wav")
        try makeWAVWithSMPLMetadata(
            sampleRate: 8_363,
            frames: [128, 144, 112, 128],
            unityNote: 57,
            loopStart: 1,
            loopEndInclusive: 3
        ).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let instrument = try SampleImporter.importSampleInstrument(from: url, name: "Looped")

        XCTAssertEqual(instrument.rootNote, Note(.a, octave: 3))
        XCTAssertEqual(instrument.loop, SampleLoop(startFrame: 1, endFrame: 4))
        XCTAssertEqual(instrument.fineTuneCents, 0)
    }

    func testImportsRootNoteFromFilenameWhenWAVHasNoSamplerMetadata() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-filename-root-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = directory.appendingPathComponent("80s Digital Bass ff A#-1.wav")
        try makeWAVWithoutMetadata(
            sampleRate: 44_100,
            frames: Array(repeating: 128, count: 512)
        ).write(to: url)

        let instrument = try SampleImporter.importSampleInstrument(from: url)

        XCTAssertEqual(instrument.rootNote, Note(.aSharp, octave: -1))
    }

    private func makeWAVWithSMPLMetadata(
        sampleRate: UInt32,
        frames: [UInt8],
        unityNote: UInt32,
        loopStart: UInt32,
        loopEndInclusive: UInt32
    ) -> Data {
        var fmt = Data()
        fmt.appendUInt16LE(1)
        fmt.appendUInt16LE(1)
        fmt.appendUInt32LE(sampleRate)
        fmt.appendUInt32LE(sampleRate)
        fmt.appendUInt16LE(1)
        fmt.appendUInt16LE(8)

        var smpl = Data()
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(1_000_000_000 / sampleRate)
        smpl.appendUInt32LE(unityNote)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(1)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(loopStart)
        smpl.appendUInt32LE(loopEndInclusive)
        smpl.appendUInt32LE(0)
        smpl.appendUInt32LE(0)

        let data = Data(frames)
        let riffSize = UInt32(4 + 8 + fmt.count + 8 + data.count + (data.count % 2) + 8 + smpl.count)

        var wav = Data()
        wav.appendASCII("RIFF")
        wav.appendUInt32LE(riffSize)
        wav.appendASCII("WAVE")
        wav.appendChunk(id: "fmt ", data: fmt)
        wav.appendChunk(id: "data", data: data)
        wav.appendChunk(id: "smpl", data: smpl)
        return wav
    }

    private func makeWAVWithoutMetadata(
        sampleRate: UInt32,
        frames: [UInt8]
    ) -> Data {
        var fmt = Data()
        fmt.appendUInt16LE(1)
        fmt.appendUInt16LE(1)
        fmt.appendUInt32LE(sampleRate)
        fmt.appendUInt32LE(sampleRate)
        fmt.appendUInt16LE(1)
        fmt.appendUInt16LE(8)

        let data = Data(frames)
        let riffSize = UInt32(4 + 8 + fmt.count + 8 + data.count + (data.count % 2))

        var wav = Data()
        wav.appendASCII("RIFF")
        wav.appendUInt32LE(riffSize)
        wav.appendASCII("WAVE")
        wav.appendChunk(id: "fmt ", data: fmt)
        wav.appendChunk(id: "data", data: data)
        return wav
    }
}

private extension Data {
    mutating func appendASCII(_ string: String) {
        append(contentsOf: string.utf8)
    }

    mutating func appendUInt16LE(_ value: UInt16) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 24) & 0xff))
    }

    mutating func appendChunk(id: String, data: Data) {
        appendASCII(id)
        appendUInt32LE(UInt32(data.count))
        append(data)
        if data.count % 2 != 0 {
            append(0)
        }
    }
}
