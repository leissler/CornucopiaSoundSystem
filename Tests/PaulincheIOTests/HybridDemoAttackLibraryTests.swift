import XCTest
import PaulincheCore
import PaulincheEngine
@testable import PaulincheIO

final class HybridDemoAttackLibraryTests: XCTestCase {
    func testAttackExtractionFindsOnsetAndKeepsOnlyTheTransient() {
        let sampleRate = 1_000.0
        let silence = Array(repeating: Float(0), count: 100)
        let body = (0..<900).map { index in
            Float(sin((Double(index) / 20) * Double.pi)) * 0.5
        }
        let sample = SampleInstrument(
            name: "Source C4",
            metadata: SampleMetadata(frameCount: 1_000, sampleRate: sampleRate, channelCount: 1),
            frames: silence + body,
            source: SampleSource(kind: .library, sourceID: "source", detail: "/Library/source.wav"),
            rootNote: Note(.c, octave: 4)
        )

        let attack = HybridDemoAttackLibrary.makeAttack(from: sample, role: .piano)

        XCTAssertEqual(attack.name, "Piano Hammer Attack")
        XCTAssertEqual(attack.rootNote, Note(.c, octave: 4))
        XCTAssertEqual(attack.metadata.sampleRate, sampleRate)
        XCTAssertEqual(attack.frames.count, 130)
        XCTAssertEqual(Array(attack.frames.prefix(2)), [Float(0), Float(0)])
        XCTAssertGreaterThan(attack.frames.map { abs($0) }.max() ?? 0, 0.5)
        XCTAssertEqual(attack.source?.sourceID, "source")
        XCTAssertNil(attack.sourceInstrumentID)
    }

    func testAttackBankRejectsMissingRoles() {
        let attack = WavetableAttack(
            name: "Only One",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 1_000, channelCount: 1),
            frames: [0, 1]
        )

        XCTAssertNil(HybridDemoAttackBank(attacks: [.bass: attack]))
    }

    func testInstalledFactoryLibraryBuildsCompleteAttackBank() throws {
        let musicRoot = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("music", isDirectory: true)
        guard FileManager.default.fileExists(atPath: musicRoot.path) else {
            throw XCTSkip("Local music library is not installed")
        }

        let bank: HybridDemoAttackBank
        do {
            bank = try HybridDemoAttackLibrary.load(searchRoots: [musicRoot])
        } catch HybridDemoAttackLibraryError.missingSamples(let names) {
            throw XCTSkip("MASCHINE factory samples not installed: \(names.joined(separator: ", "))")
        }

        XCTAssertEqual(bank.count, HybridDemoAttackRole.allCases.count)
        for role in HybridDemoAttackRole.allCases {
            XCTAssertGreaterThan(bank[role].frames.count, 1)
            XCTAssertEqual(bank[role].metadata.channelCount, 1)
            XCTAssertEqual(bank[role].source?.kind, .library)
        }

        let song = HybridWavetableDemoSong.make(attacks: bank)
        let compilation = TargetLabCompiler.compileWithAutoFixes(
            song: song,
            profile: .amiga500OCSPAL512K
        )
        let package = try XCTUnwrap(compilation.package)
        XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes)

        let audio = OfflineRenderer.render(
            song: song,
            options: OfflineRenderOptions(sampleRate: 11_025, maxSeconds: 12)
        )
        let peak = audio.map { abs($0) }.max() ?? 0
        let rms = sqrt(audio.reduce(Float(0)) { $0 + ($1 * $1) } / Float(max(1, audio.count)))
        XCTAssertTrue(audio.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms, 0.015)
        XCTAssertGreaterThan(peak, 0.08)
        XCTAssertLessThan(peak, 0.95)
    }
}
