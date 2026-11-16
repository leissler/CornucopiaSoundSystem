import Foundation
import PaulincheCore
import XCTest
@testable import PaulincheIO

final class OCSPackageExporterTests: XCTestCase {
    func testExportsCompiledPackageDirectory() throws {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-ocs-\(UUID().uuidString)")
            .appendingPathExtension("ocs-package")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let sample = SampleInstrument(
            name: "Hot Sample",
            metadata: SampleMetadata(frameCount: 1_000, sampleRate: 22_050, channelCount: 1),
            frames: (0..<1_000).map { index in Float(sin(Double(index) / 20.0)) },
            source: SampleSource(kind: .created),
            rootNote: Note(.c, octave: 4),
            loop: SampleLoop(startFrame: 100, endFrame: 700)
        )
        var song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 5))
        song.patterns[0].rows[0].cells[0].effect = .preciseTonePortamento(rate: 0.26)
        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)

        let manifest = try OCSPackageExporter.export(result, to: outputURL)

        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.appendingPathComponent("manifest.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.appendingPathComponent("events.json").path))
        XCTAssertEqual(manifest.formatVersion, 1)
        XCTAssertEqual(manifest.package.profile.id, TargetProfile.amiga500OCSPAL512K.id)
        XCTAssertEqual(manifest.package.autoFixes.count, 1)
        XCTAssertEqual(manifest.sampleFiles.count, 1)

        let sampleFile = try XCTUnwrap(manifest.sampleFiles.first)
        XCTAssertEqual(sampleFile.byteCount, 712)
        XCTAssertEqual(try XCTUnwrap(sampleFile.sourceSampleRate), 15_694, accuracy: 1)
        XCTAssertEqual(sampleFile.loop?.startFrame, 71)
        XCTAssertEqual(sampleFile.loop?.lengthFrames, 427)
        let sampleData = try Data(contentsOf: outputURL.appendingPathComponent(sampleFile.path))
        XCTAssertEqual(sampleData.count, sampleFile.byteCount)

        let manifestData = try Data(contentsOf: outputURL.appendingPathComponent("manifest.json"))
        let decodedManifest = try JSONDecoder().decode(OCSPackageManifest.self, from: manifestData)
        XCTAssertEqual(decodedManifest, manifest)

        let eventData = try Data(contentsOf: outputURL.appendingPathComponent("events.json"))
        let events = try JSONDecoder().decode(OCSEventStream.self, from: eventData)
        XCTAssertEqual(events.channelCount, 4)
        XCTAssertEqual(events.patterns[0].rows[0].cells[0].noteMIDINote, Note(.c, octave: 5).midiNote)
        XCTAssertEqual(events.patterns[0].rows[0].cells[0].instrument, 0)
        XCTAssertEqual(events.patterns[0].rows[0].cells[0].effectCode, EffectCommand.preciseTonePortamentoCode)
        XCTAssertEqual(events.patterns[0].rows[0].cells[0].exactTonePortamentoRate ?? 0, 0.26, accuracy: 0.000_001)
    }

    func testExportsHybridAsOnePreludeAndFrameBankAsset() throws {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-hybrid-\(UUID().uuidString)")
            .appendingPathExtension("ocs-package")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        var wavetable = WavetableInstrument(
            name: "Hybrid Bell",
            waveform: .custom,
            frameCount: 2,
            frameSize: 16,
            frames: Array(repeating: 1, count: 32)
        )
        wavetable.attack = WavetableAttack(
            name: "Mallet",
            metadata: SampleMetadata(frameCount: 20, sampleRate: 16 * 261.625_565, channelCount: 1),
            frames: Array(repeating: -1, count: 20),
            rootNote: Note(.c, octave: 4),
            crossfadeCycles: 1
        )
        let song = makeSong(instrument: .wavetable(wavetable), note: Note(.c, octave: 4))
        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)

        let manifest = try OCSPackageExporter.export(result, to: outputURL)
        let sampleFile = try XCTUnwrap(manifest.sampleFiles.first)
        let bodyOffset = try XCTUnwrap(sampleFile.wavetableBodyOffsetBytes)
        let data = try Data(contentsOf: outputURL.appendingPathComponent(sampleFile.path))

        XCTAssertEqual(bodyOffset, 20)
        XCTAssertEqual(sampleFile.byteCount, 52)
        XCTAssertEqual(data.count, 52)
        XCTAssertEqual(Int8(bitPattern: data[0]), -127)
        XCTAssertEqual(Int8(bitPattern: data[bodyOffset]), 127)
    }

    func testExportsReducedWavetableBankWithPitchCompensationMetadata() throws {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("paulinche-reduced-wave-\(UUID().uuidString)")
            .appendingPathExtension("ocs-package")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let wavetable = WavetableInstrument(
            name: "High Pulse",
            waveform: .pulse,
            frameCount: 2,
            frameSize: 64
        )
        let song = makeSong(
            instrument: .wavetable(wavetable),
            note: Note(.c, octave: 5)
        )
        let result = TargetLabCompiler.compileWithAutoFixes(
            song: song,
            profile: .amiga500OCSPAL512K
        )

        let manifest = try OCSPackageExporter.export(result, to: outputURL)
        let sampleFile = try XCTUnwrap(manifest.sampleFiles.first)

        XCTAssertEqual(sampleFile.wavetableFrameSize, 32)
        XCTAssertEqual(sampleFile.wavetablePeriodScale, 2)
        XCTAssertEqual(sampleFile.byteCount, 64)
        let data = try Data(contentsOf: outputURL.appendingPathComponent(sampleFile.path))
        XCTAssertEqual(data.count, 64)
    }

    private func makeSong(instrument: Instrument, note: Note) -> PaulincheSong {
        var pattern = Pattern(id: Pattern.defaultID, rowCount: 1)
        pattern.rows[0] = PatternRow(cells: [
            PatternCell(note: note, instrument: 0),
            PatternCell(),
            PatternCell(),
            PatternCell(),
        ])
        return PaulincheSong(
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: [instrument]
        )
    }
}
