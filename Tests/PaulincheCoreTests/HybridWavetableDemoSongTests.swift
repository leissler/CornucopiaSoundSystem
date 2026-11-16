import XCTest
@testable import PaulincheCore

final class HybridWavetableDemoSongTests: XCTestCase {
    func testDemoUsesEveryAttackAsAnEmbeddedHybridInstrument() throws {
        let song = HybridWavetableDemoSong.make(attacks: try makeAttackBank())

        XCTAssertEqual(song.title, "Hybrid Transient Showcase")
        XCTAssertEqual(song.channelCount, 4)
        XCTAssertEqual(song.patterns.count, 4)
        XCTAssertEqual(song.orders.count, 4)
        XCTAssertEqual(song.instruments.count, HybridDemoAttackRole.allCases.count)
        XCTAssertTrue(song.instruments.allSatisfy {
            guard case let .wavetable(wavetable) = $0 else { return false }
            return wavetable.attack?.frames.isEmpty == false
        })

        let usedInstruments = Set(song.patterns.flatMap { pattern in
            pattern.rows.flatMap { row in row.cells.compactMap(\.instrument) }
        })
        XCTAssertEqual(usedInstruments, Set(song.instruments.indices))
    }

    func testDemoCompilesWithinTheOCS512KProfile() throws {
        let song = HybridWavetableDemoSong.make(attacks: try makeAttackBank())

        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)
        let package = try XCTUnwrap(result.package)

        XCTAssertLessThanOrEqual(package.memory.usedBytes, package.memory.availableBytes)
        XCTAssertEqual(package.instruments.count, song.instruments.count)
    }

    private func makeAttackBank() throws -> HybridDemoAttackBank {
        var attacks: [HybridDemoAttackRole: WavetableAttack] = [:]
        for (index, role) in HybridDemoAttackRole.allCases.enumerated() {
            let frames = (0..<256).map { frame in
                Float(sin((Double(frame + index) / 256) * Double.pi * 8)) * 0.7
            }
            attacks[role] = WavetableAttack(
                name: role.rawValue,
                metadata: SampleMetadata(frameCount: frames.count, sampleRate: 11_025, channelCount: 1),
                frames: frames,
                rootNote: Note(.c, octave: 4),
                level: 0.8,
                crossfadeCycles: 1
            )
        }
        return try XCTUnwrap(HybridDemoAttackBank(attacks: attacks))
    }
}
