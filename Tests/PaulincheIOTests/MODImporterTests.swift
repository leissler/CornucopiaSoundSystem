import XCTest
import PaulincheCore
@testable import PaulincheIO

final class MODImporterTests: XCTestCase {
    func testImportsMinimalFourChannelMOD() throws {
        let data = makeMinimalMOD()

        let song = try MODImporter.importSong(from: data)

        XCTAssertEqual(song.title, "Tiny Mod")
        XCTAssertEqual(song.playbackMode, .modCompatible)
        XCTAssertEqual(song.orders.map(\.patternID), [0])
        XCTAssertEqual(song.patterns.count, 1)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 3))
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].amigaPeriod, 428)
        XCTAssertEqual(song.instruments.count, 31)

        guard case let .sample(sample) = song.instruments[0] else {
            return XCTFail("Expected sample instrument")
        }
        XCTAssertEqual(sample.name, "Kick")
        XCTAssertEqual(sample.defaultVolume, 64)
        XCTAssertEqual(sample.frames.count, 4)
        XCTAssertEqual(sample.loop, SampleLoop(startFrame: 2, endFrame: 4))
        XCTAssertEqual(sample.source?.kind, .importedMOD)
        XCTAssertEqual(sample.source?.bankID, BuiltInSampleBanks.importedMODBankID)
    }

    func testBuildsImportedSampleBank() throws {
        let song = try MODImporter.importSong(from: makeMinimalMOD())

        let bank = MODImporter.importedSampleBank(from: song)

        XCTAssertEqual(bank.id, BuiltInSampleBanks.importedMODBankID)
        XCTAssertEqual(bank.samples.map(\.name), ["Kick"])
        XCTAssertEqual(bank.samples[0].tags, ["imported", "mod"])
    }

    func testImportsLegacyFifteenSampleMODWithoutSignature() throws {
        let data = makeMinimalLegacyMOD()

        let song = try MODImporter.importSong(from: data)

        XCTAssertEqual(song.title, "Old Mod")
        XCTAssertEqual(song.playbackMode, .modCompatible)
        XCTAssertEqual(song.orders.map(\.patternID), [0])
        XCTAssertEqual(song.patterns.count, 1)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].note, Note(.c, octave: 3))
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertEqual(song.patterns[0].rows[0].cells[0].amigaPeriod, 428)
        XCTAssertEqual(song.patterns[0].rows[1].cells[1].note, Note(.e, octave: 4))
        XCTAssertEqual(song.patterns[0].rows[2].cells[1].note, Note(.b, octave: 4))
        XCTAssertEqual(song.instruments.count, 1)
    }

    func testImportsTheFlagF02SpeedEffect() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Data/the-flag.mod")

        let song = try MODImporter.importSong(from: url)
        let cell = song.patterns[0].rows[0x1e].cells[1]

        XCTAssertEqual(cell.effect, EffectCommand(code: "F", argument: 0x02))
    }

    func testImportsStoredPatternBlocksBeyondOrderTableReferences() throws {
        var data = makeMinimalMOD()
        let sampleData = Data(data.suffix(4))
        data.removeLast(4)
        var hiddenPattern = Data(repeating: 0, count: 1024)
        writePatternCell(period: 170, sample: 1, into: &hiddenPattern, row: 2, channel: 3)
        data.append(hiddenPattern)
        data.append(sampleData)

        let song = try MODImporter.importSong(from: data)

        XCTAssertEqual(song.orders.map(\.patternID), [0])
        XCTAssertEqual(song.patterns.count, 2)
        XCTAssertEqual(song.patterns[1].rows[2].cells[3].note, Note(.e, octave: 4))
    }

    private func makeMinimalMOD() -> Data {
        var data = Data(repeating: 0, count: 1084)
        writeASCII("Tiny Mod", into: &data, offset: 0, count: 20)
        writeASCII("Kick", into: &data, offset: 20, count: 22)
        writeUInt16BE(2, into: &data, offset: 42) // sample length in words = 4 bytes
        data[45] = 64
        writeUInt16BE(1, into: &data, offset: 46)
        writeUInt16BE(4, into: &data, offset: 48)
        data[950] = 1
        data[952] = 0
        writeASCII("M.K.", into: &data, offset: 1080, count: 4)

        var pattern = Data(repeating: 0, count: 1024)
        // sample 1, C-3 period 428, no effect
        pattern[0] = UInt8((428 >> 8) & 0x0f)
        pattern[1] = UInt8(428 & 0xff)
        pattern[2] = 0x10
        pattern[3] = 0x00
        data.append(pattern)
        data.append(contentsOf: [0, 64, 128, 255])
        return data
    }

    private func makeMinimalLegacyMOD() -> Data {
        var data = Data(repeating: 0, count: 600)
        writeASCII("Old Mod", into: &data, offset: 0, count: 20)
        writeASCII("Legacy Kick", into: &data, offset: 20, count: 22)
        writeUInt16BE(2, into: &data, offset: 42) // sample length in words = 4 bytes
        data[45] = 64
        writeUInt16BE(0, into: &data, offset: 46)
        writeUInt16BE(1, into: &data, offset: 48)
        data[470] = 1
        data[472] = 0

        var pattern = Data(repeating: 0, count: 1024)
        pattern[0] = UInt8((428 >> 8) & 0x0f)
        pattern[1] = UInt8(428 & 0xff)
        pattern[2] = 0x10
        pattern[3] = 0x00
        writePatternCell(period: 170, sample: 1, into: &pattern, row: 1, channel: 1)
        writePatternCell(period: 113, sample: 1, into: &pattern, row: 2, channel: 1)
        data.append(pattern)
        data.append(contentsOf: [0, 64, 128, 255])
        return data
    }

    private func writePatternCell(period: UInt16, sample: UInt8, into pattern: inout Data, row: Int, channel: Int) {
        let offset = row * 16 + channel * 4
        pattern[offset] = (sample & 0xf0) | UInt8((period >> 8) & 0x0f)
        pattern[offset + 1] = UInt8(period & 0xff)
        pattern[offset + 2] = (sample & 0x0f) << 4
        pattern[offset + 3] = 0
    }

    private func writeASCII(_ string: String, into data: inout Data, offset: Int, count: Int) {
        let bytes = Array(string.utf8.prefix(count))
        for (index, byte) in bytes.enumerated() {
            data[offset + index] = byte
        }
    }

    private func writeUInt16BE(_ value: UInt16, into data: inout Data, offset: Int) {
        data[offset] = UInt8((value >> 8) & 0xff)
        data[offset + 1] = UInt8(value & 0xff)
    }
}
