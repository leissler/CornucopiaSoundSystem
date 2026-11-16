import XCTest
import PaulincheCore
@testable import PaulincheIO

final class LibXMPModuleImporterTests: XCTestCase {
    func testImportsS3MFixtureThroughLibXMP() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("libxmp-\(UUID().uuidString).s3m")
        try makeS3M().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let song = try LibXMPModuleImporter.importSong(from: url)

        XCTAssertEqual(song.title, "Synthetic S3M")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.tempo, 130)
        XCTAssertEqual(song.speed, 3)
        XCTAssertEqual(song.orders.count, 2)
        XCTAssertEqual(song.patterns.count, 2)
        XCTAssertEqual(song.instruments.count, 2)
        XCTAssertGreaterThan(song.instruments.filter(\.isVisibleInInstrumentList).count, 0)

        let firstCell = song.patterns[0].rows[0].cells[0]
        XCTAssertEqual(firstCell.note?.pitchClass, .aSharp)
        XCTAssertEqual(firstCell.instrument, 0)
        XCTAssertEqual(firstCell.effect, EffectCommand(code: "A3", argument: 0x03))

        let bank = LibXMPModuleImporter.importedSampleBank(from: song)
        XCTAssertEqual(bank.id, BuiltInSampleBanks.importedModuleBankID)
        XCTAssertGreaterThan(bank.samples.count, 0)
    }

    /// Builds a minimal but complete ScreamTracker 3 module: two sampled
    /// instruments, two patterns and an order list, laid out on the 16-byte
    /// paragraph grid S3M parapointers require.
    private func makeS3M() -> Data {
        let orders: [UInt8] = [0, 1]
        let instrumentCount = 2
        let patternCount = 2
        let sampleLength = 256

        var header = Data(repeating: 0, count: 0x60)
        writeASCII("Synthetic S3M", into: &header, offset: 0, count: 28)
        header[0x1C] = 0x1A
        header[0x1D] = 16
        writeUInt16LE(UInt16(orders.count), into: &header, offset: 0x20)
        writeUInt16LE(UInt16(instrumentCount), into: &header, offset: 0x22)
        writeUInt16LE(UInt16(patternCount), into: &header, offset: 0x24)
        writeUInt16LE(0x1320, into: &header, offset: 0x28)
        writeUInt16LE(2, into: &header, offset: 0x2A)
        writeASCII("SCRM", into: &header, offset: 0x2C, count: 4)
        header[0x30] = 64
        header[0x31] = 3
        header[0x32] = 130
        header[0x33] = 0xB0
        for channel in 0..<32 {
            header[0x40 + channel] = channel < 4 ? UInt8(channel % 2 == 0 ? channel / 2 : 8 + channel / 2) : 0xFF
        }

        var file = header
        file.append(contentsOf: orders)
        let pointerTableOffset = file.count
        file.append(Data(repeating: 0, count: (instrumentCount + patternCount) * 2))
        padToParagraph(&file)

        var instrumentParagraphs: [Int] = []
        var sampleFieldOffsets: [Int] = []
        for index in 0..<instrumentCount {
            instrumentParagraphs.append(file.count / 16)
            var instrument = Data(repeating: 0, count: 0x50)
            instrument[0] = 1
            writeUInt32LE(UInt32(sampleLength), into: &instrument, offset: 0x10)
            writeUInt32LE(0, into: &instrument, offset: 0x14)
            writeUInt32LE(UInt32(sampleLength), into: &instrument, offset: 0x18)
            instrument[0x1C] = 48
            instrument[0x1F] = 0x01
            writeUInt32LE(8_363, into: &instrument, offset: 0x20)
            writeASCII(index == 0 ? "Saw" : "Square", into: &instrument, offset: 0x30, count: 28)
            writeASCII("SCRS", into: &instrument, offset: 0x4C, count: 4)
            sampleFieldOffsets.append(file.count + 0x0D)
            file.append(instrument)
            padToParagraph(&file)
        }

        var patternParagraphs: [Int] = []
        for patternIndex in 0..<patternCount {
            patternParagraphs.append(file.count / 16)
            var rows = Data()
            for row in 0..<64 {
                if row == 0 {
                    let note: UInt8 = patternIndex == 0 ? 0x4A : 0x40
                    rows.append(contentsOf: [0x20 | 0x80, note, 1, 1, 3])
                } else if row % 8 == 0 {
                    rows.append(contentsOf: [0x21, 0x50, 2])
                }
                rows.append(0)
            }
            appendUInt16LE(UInt16(rows.count + 2), to: &file)
            file.append(rows)
            padToParagraph(&file)
        }

        for index in 0..<instrumentCount {
            let paragraph = file.count / 16
            file[sampleFieldOffsets[index]] = UInt8((paragraph >> 16) & 0xFF)
            file[sampleFieldOffsets[index] + 1] = UInt8(paragraph & 0xFF)
            file[sampleFieldOffsets[index] + 2] = UInt8((paragraph >> 8) & 0xFF)
            for frame in 0..<sampleLength {
                let value = index == 0
                    ? UInt8(frame & 0xFF)
                    : (frame < sampleLength / 2 ? 0x20 : 0xE0)
                file.append(value)
            }
            padToParagraph(&file)
        }

        for (slot, paragraph) in (instrumentParagraphs + patternParagraphs).enumerated() {
            let offset = pointerTableOffset + slot * 2
            file[offset] = UInt8(paragraph & 0xFF)
            file[offset + 1] = UInt8((paragraph >> 8) & 0xFF)
        }
        return file
    }

    private func padToParagraph(_ data: inout Data) {
        let remainder = data.count % 16
        guard remainder != 0 else { return }
        data.append(Data(repeating: 0, count: 16 - remainder))
    }

    private func writeASCII(_ string: String, into data: inout Data, offset: Int, count: Int) {
        for (index, byte) in string.utf8.prefix(count).enumerated() {
            data[offset + index] = byte
        }
    }

    private func writeUInt16LE(_ value: UInt16, into data: inout Data, offset: Int) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8(value >> 8)
    }

    private func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8(value >> 8))
    }

    private func writeUInt32LE(_ value: UInt32, into data: inout Data, offset: Int) {
        for byte in 0..<4 {
            data[offset + byte] = UInt8((value >> (8 * UInt32(byte))) & 0xFF)
        }
    }
}
