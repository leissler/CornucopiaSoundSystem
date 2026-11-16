import XCTest
import PaulincheCore
@testable import PaulincheIO

final class XMImporterTests: XCTestCase {
    func testImportsMinimalXM() throws {
        let song = try XMImporter.importSong(from: makeMinimalXM())

        XCTAssertEqual(song.title, "Tiny XM")
        XCTAssertEqual(song.speed, 6)
        XCTAssertEqual(song.tempo, 125)
        XCTAssertEqual(song.orders.map(\.patternID), [0])
        XCTAssertEqual(song.patterns.count, 1)
        XCTAssertEqual(song.patterns[0].rows.count, 64)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 4))
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].volume, 64)
        XCTAssertEqual(song.patterns[0].rows[1].cells[1].note, Note(.e, octave: 4))
        XCTAssertEqual(song.patterns[0].rows[1].cells[1].effect, EffectCommand(code: "F", argument: 0x7d))
        XCTAssertEqual(song.instruments.count, 1)

        guard case let .sample(sample) = song.instruments[0] else {
            return XCTFail("Expected sample instrument")
        }
        XCTAssertEqual(sample.name, "Kick")
        XCTAssertEqual(sample.defaultVolume, 64)
        XCTAssertEqual(sample.frames, [0, 0.5, -0.5, -1])
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 1, endFrame: 3))
        XCTAssertEqual(sample.source?.kind, .importedXM)
        XCTAssertEqual(sample.source?.bankID, BuiltInSampleBanks.importedXMBankID)
    }

    func testBuildsImportedSampleBank() throws {
        let song = try XMImporter.importSong(from: makeMinimalXM())

        let bank = XMImporter.importedSampleBank(from: song)

        XCTAssertEqual(bank.id, BuiltInSampleBanks.importedXMBankID)
        XCTAssertEqual(bank.samples.map(\.name), ["Kick"])
        XCTAssertEqual(bank.samples[0].tags, ["imported", "xm"])
    }

    func testResolvesInstrumentSampleMapAndRelativeNote() throws {
        let song = try XMImporter.importSong(from: makeMappedXM())

        XCTAssertEqual(song.instruments.count, 2)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].instrument, 1)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 3))
        XCTAssertEqual(song.patterns[0].rows[1].cells[0].instrument, 0)
        XCTAssertEqual(song.patterns[0].rows[1].cells[0].note, Note(.e, octave: 4))

        guard case let .sample(secondSample) = song.instruments[1] else {
            return XCTFail("Expected second sample instrument")
        }
        XCTAssertEqual(secondSample.finetune, -32)
    }

    func testImportsWideXMWithEnvelopeAndTrackerSampleRate() throws {
        let song = try XMImporter.importSong(from: makeWideEnvelopeXM())

        XCTAssertEqual(song.channelCount, 10)
        XCTAssertEqual(song.patterns[0].rows[0].cells.count, 10)
        XCTAssertEqual(song.patterns[0].rows[0].cells[1].effect, EffectCommand(code: "E", argument: 0xdc))

        guard case let .sample(sample) = song.instruments[0] else {
            return XCTFail("Expected sample instrument")
        }
        XCTAssertEqual(sample.metadata.sampleRate, 8_363)
        XCTAssertEqual(sample.finetune, -36)
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 0, endFrame: 50))
        XCTAssertEqual(sample.volumeEnvelope?.points.first, SampleVolumeEnvelopePoint(tick: 0, value: 48))
        XCTAssertEqual(sample.volumeEnvelope?.points.last, SampleVolumeEnvelopePoint(tick: 141, value: 0))
    }

    private func makeMinimalXM() -> Data {
        var data = Data(repeating: 0, count: 336)
        writeASCII("Extended Module: ", into: &data, offset: 0, count: 17)
        writeASCII("Tiny XM", into: &data, offset: 17, count: 20)
        data[37] = 0x1a
        writeASCII("Paulinche Test", into: &data, offset: 38, count: 20)
        writeUInt16LE(0x0104, into: &data, offset: 58)
        writeUInt32LE(276, into: &data, offset: 60)
        writeUInt16LE(1, into: &data, offset: 64)
        writeUInt16LE(0, into: &data, offset: 66)
        writeUInt16LE(4, into: &data, offset: 68)
        writeUInt16LE(1, into: &data, offset: 70)
        writeUInt16LE(1, into: &data, offset: 72)
        writeUInt16LE(0, into: &data, offset: 74)
        writeUInt16LE(6, into: &data, offset: 76)
        writeUInt16LE(125, into: &data, offset: 78)
        data[80] = 0

        var patternBody = Data()
        patternBody.append(contentsOf: [49, 1, 0x50, 0, 0])
        patternBody.append(contentsOf: [0x80, 0x80, 0x80])
        patternBody.append(0x80)
        patternBody.append(contentsOf: [0x9b, 53, 1, 0x0f, 0x7d])
        patternBody.append(contentsOf: [0x80, 0x80])
        patternBody.append(Data(repeating: 0x80, count: (64 - 2) * 4))

        var patternHeader = Data(repeating: 0, count: 9)
        writeUInt32LE(9, into: &patternHeader, offset: 0)
        patternHeader[4] = 0
        writeUInt16LE(64, into: &patternHeader, offset: 5)
        writeUInt16LE(UInt16(patternBody.count), into: &patternHeader, offset: 7)
        data.append(patternHeader)
        data.append(patternBody)

        var instrument = Data(repeating: 0, count: 263)
        writeUInt32LE(263, into: &instrument, offset: 0)
        writeASCII("Tiny Instrument", into: &instrument, offset: 4, count: 22)
        instrument[26] = 0
        writeUInt16LE(1, into: &instrument, offset: 27)
        writeUInt32LE(40, into: &instrument, offset: 29)
        data.append(instrument)

        var sampleHeader = Data(repeating: 0, count: 40)
        writeUInt32LE(4, into: &sampleHeader, offset: 0)
        writeUInt32LE(1, into: &sampleHeader, offset: 4)
        writeUInt32LE(2, into: &sampleHeader, offset: 8)
        sampleHeader[12] = 64
        sampleHeader[13] = 0
        sampleHeader[14] = 1
        sampleHeader[15] = 128
        sampleHeader[16] = 0
        writeASCII("Kick", into: &sampleHeader, offset: 18, count: 22)
        data.append(sampleHeader)
        data.append(contentsOf: [0, 64, 128, 192])
        return data
    }

    private func makeMappedXM() -> Data {
        var data = Data(repeating: 0, count: 336)
        writeASCII("Extended Module: ", into: &data, offset: 0, count: 17)
        writeASCII("Mapped XM", into: &data, offset: 17, count: 20)
        data[37] = 0x1a
        writeASCII("Paulinche Test", into: &data, offset: 38, count: 20)
        writeUInt16LE(0x0104, into: &data, offset: 58)
        writeUInt32LE(276, into: &data, offset: 60)
        writeUInt16LE(1, into: &data, offset: 64)
        writeUInt16LE(0, into: &data, offset: 66)
        writeUInt16LE(4, into: &data, offset: 68)
        writeUInt16LE(1, into: &data, offset: 70)
        writeUInt16LE(1, into: &data, offset: 72)
        writeUInt16LE(0, into: &data, offset: 74)
        writeUInt16LE(6, into: &data, offset: 76)
        writeUInt16LE(125, into: &data, offset: 78)
        data[80] = 0

        var patternBody = Data()
        patternBody.append(contentsOf: [49, 1, 0x50, 0, 0])
        patternBody.append(contentsOf: [0x80, 0x80, 0x80])
        patternBody.append(contentsOf: [0x81, 53])
        patternBody.append(contentsOf: [0x80, 0x80, 0x80])
        patternBody.append(Data(repeating: 0x80, count: (64 - 2) * 4))

        var patternHeader = Data(repeating: 0, count: 9)
        writeUInt32LE(9, into: &patternHeader, offset: 0)
        patternHeader[4] = 0
        writeUInt16LE(64, into: &patternHeader, offset: 5)
        writeUInt16LE(UInt16(patternBody.count), into: &patternHeader, offset: 7)
        data.append(patternHeader)
        data.append(patternBody)

        var instrument = Data(repeating: 0, count: 263)
        writeUInt32LE(263, into: &instrument, offset: 0)
        writeASCII("Mapped Instrument", into: &instrument, offset: 4, count: 22)
        instrument[26] = 0
        writeUInt16LE(2, into: &instrument, offset: 27)
        writeUInt32LE(40, into: &instrument, offset: 29)
        instrument[33 + 48] = 1
        data.append(instrument)

        var firstSampleHeader = Data(repeating: 0, count: 40)
        writeUInt32LE(4, into: &firstSampleHeader, offset: 0)
        firstSampleHeader[12] = 64
        firstSampleHeader[13] = 0
        firstSampleHeader[14] = 0
        firstSampleHeader[15] = 128
        firstSampleHeader[16] = 0
        writeASCII("Root", into: &firstSampleHeader, offset: 18, count: 22)
        data.append(firstSampleHeader)

        var secondSampleHeader = Data(repeating: 0, count: 40)
        writeUInt32LE(4, into: &secondSampleHeader, offset: 0)
        secondSampleHeader[12] = 64
        secondSampleHeader[13] = UInt8(bitPattern: Int8(-32))
        secondSampleHeader[14] = 0
        secondSampleHeader[15] = 128
        secondSampleHeader[16] = UInt8(bitPattern: Int8(-12))
        writeASCII("Low", into: &secondSampleHeader, offset: 18, count: 22)
        data.append(secondSampleHeader)

        data.append(contentsOf: [0, 64, 0, 192])
        data.append(contentsOf: [0, 32, 224, 0])
        return data
    }

    private func makeWideEnvelopeXM() -> Data {
        let channelCount = 10
        var data = Data(repeating: 0, count: 336)
        writeASCII("Extended Module: ", into: &data, offset: 0, count: 17)
        writeASCII("Wide XM", into: &data, offset: 17, count: 20)
        data[37] = 0x1a
        writeASCII("Paulinche Test", into: &data, offset: 38, count: 20)
        writeUInt16LE(0x0104, into: &data, offset: 58)
        writeUInt32LE(276, into: &data, offset: 60)
        writeUInt16LE(1, into: &data, offset: 64)
        writeUInt16LE(0, into: &data, offset: 66)
        writeUInt16LE(UInt16(channelCount), into: &data, offset: 68)
        writeUInt16LE(1, into: &data, offset: 70)
        writeUInt16LE(1, into: &data, offset: 72)
        writeUInt16LE(1, into: &data, offset: 74)
        writeUInt16LE(6, into: &data, offset: 76)
        writeUInt16LE(125, into: &data, offset: 78)
        data[80] = 0

        var patternBody = Data()
        patternBody.append(contentsOf: [49, 1, 0x40, 0, 0])
        patternBody.append(contentsOf: [0x98, 0x0e, 0xdc])
        patternBody.append(Data(repeating: 0x80, count: channelCount - 2))
        patternBody.append(Data(repeating: 0x80, count: (64 - 1) * channelCount))

        var patternHeader = Data(repeating: 0, count: 9)
        writeUInt32LE(9, into: &patternHeader, offset: 0)
        writeUInt16LE(64, into: &patternHeader, offset: 5)
        writeUInt16LE(UInt16(patternBody.count), into: &patternHeader, offset: 7)
        data.append(patternHeader)
        data.append(patternBody)

        var instrument = Data(repeating: 0, count: 263)
        writeUInt32LE(263, into: &instrument, offset: 0)
        writeASCII("Pad", into: &instrument, offset: 4, count: 22)
        writeUInt16LE(1, into: &instrument, offset: 27)
        writeUInt32LE(40, into: &instrument, offset: 29)
        writeUInt16LE(0, into: &instrument, offset: 129)
        writeUInt16LE(48, into: &instrument, offset: 131)
        writeUInt16LE(141, into: &instrument, offset: 133)
        writeUInt16LE(0, into: &instrument, offset: 135)
        instrument[225] = 2
        instrument[233] = 0x01
        data.append(instrument)

        let frameCount = 64
        var sampleHeader = Data(repeating: 0, count: 40)
        writeUInt32LE(UInt32(frameCount * 2), into: &sampleHeader, offset: 0)
        writeUInt32LE(0, into: &sampleHeader, offset: 4)
        writeUInt32LE(50 * 2, into: &sampleHeader, offset: 8)
        sampleHeader[12] = 48
        sampleHeader[13] = UInt8(bitPattern: Int8(-36))
        sampleHeader[14] = 0x01 | 0x10
        sampleHeader[15] = 128
        writeASCII("Pad", into: &sampleHeader, offset: 18, count: 22)
        data.append(sampleHeader)

        var previous = Int16(0)
        for index in 0..<frameCount {
            let value = Int16(Double(Int16.max) * 0.5 * sin(Double(index) / Double(frameCount) * 2 * .pi))
            var delta = Data(count: 2)
            writeUInt16LE(UInt16(bitPattern: value &- previous), into: &delta, offset: 0)
            data.append(delta)
            previous = value
        }
        return data
    }

    private func writeASCII(_ string: String, into data: inout Data, offset: Int, count: Int) {
        let bytes = Array(string.utf8.prefix(count))
        for (index, byte) in bytes.enumerated() {
            data[offset + index] = byte
        }
    }

    private func writeUInt16LE(_ value: UInt16, into data: inout Data, offset: Int) {
        data[offset] = UInt8(value & 0xff)
        data[offset + 1] = UInt8((value >> 8) & 0xff)
    }

    private func writeUInt32LE(_ value: UInt32, into data: inout Data, offset: Int) {
        data[offset] = UInt8(value & 0xff)
        data[offset + 1] = UInt8((value >> 8) & 0xff)
        data[offset + 2] = UInt8((value >> 16) & 0xff)
        data[offset + 3] = UInt8((value >> 24) & 0xff)
    }
}
