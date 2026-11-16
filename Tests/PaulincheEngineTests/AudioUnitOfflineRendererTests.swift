import XCTest
@testable import PaulincheEngine

/// Covers the offline AU-hosting layer against Apple's own built-in AUs
/// (`AUDelay`, `DLSMusicDevice`) so CI needs no third-party plugin installs.
final class AudioUnitOfflineRendererTests: XCTestCase {
    func testDiscoveryFindsBuiltInDelay() {
        let effects = AudioUnitDiscovery.effects()
        XCTAssertTrue(effects.contains { $0.name.contains("Delay") && $0.manufacturerName == "Apple" })
    }

    func testDiscoveryFindsBuiltInDLSSynth() {
        let instruments = AudioUnitDiscovery.instruments()
        XCTAssertTrue(instruments.contains { $0.name.contains("DLS") && $0.manufacturerName == "Apple" })
    }

    func testEffectChainRendersNonSilentAudio() async throws {
        guard let delay = builtInDelay() else {
            throw XCTSkip("AUDelay is not available on this system")
        }
        let instance = try await AudioUnitInstance.instantiate(delay)

        let sampleRate = 44_100.0
        let toneFrames = Self.sineWave(seconds: 0.2, frequency: 440, sampleRate: sampleRate)

        let result = try await AudioUnitOfflineRenderer.renderEffectChain(
            frames: toneFrames,
            sampleRate: sampleRate,
            chain: [instance]
        )

        XCTAssertFalse(result.frames.isEmpty)
        XCTAssertTrue(result.frames.contains { abs($0) > 0.01 })
        // A delay's wet tail should extend rendering past the dry input length.
        XCTAssertGreaterThan(result.frames.count, toneFrames.count)
    }

    func testInstrumentNoteRendersNonSilentAudio() async throws {
        guard let dls = builtInDLSSynth() else {
            throw XCTSkip("DLSMusicDevice is not available on this system")
        }
        let instance = try await AudioUnitInstance.instantiate(dls)

        let result = try await AudioUnitOfflineRenderer.renderInstrumentNote(
            instrument: instance,
            pitch: 60,
            velocity: 100,
            holdSeconds: 0.3,
            sampleRate: 44_100
        )

        XCTAssertFalse(result.frames.isEmpty)
        XCTAssertTrue(result.frames.contains { abs($0) > 0.01 })
        // The safety cap is 60s; a single held note plus release tail must
        // terminate long before that.
        XCTAssertLessThan(Double(result.frames.count) / result.sampleRate, 30)
    }

    // MARK: Fixtures

    private func builtInDelay() -> AudioUnitDescriptor? {
        AudioUnitDiscovery.effects().first { $0.name.contains("Delay") && $0.manufacturerName == "Apple" }
    }

    private func builtInDLSSynth() -> AudioUnitDescriptor? {
        AudioUnitDiscovery.instruments().first { $0.name.contains("DLS") && $0.manufacturerName == "Apple" }
    }

    private static func sineWave(seconds: Double, frequency: Double, sampleRate: Double) -> [Float] {
        let frameCount = Int(seconds * sampleRate)
        return (0..<frameCount).map { frame in
            Float(sin(2 * Double.pi * frequency * Double(frame) / sampleRate)) * 0.5
        }
    }
}
