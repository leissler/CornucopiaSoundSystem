import XCTest
@testable import PaulincheEngine

/// Lifecycle sanity for the live-preview engines — start/stop/rebuild/teardown
/// must not crash or throw. Actually hearing the result needs a human at
/// speakers; that's out of reach for CI.
@MainActor
final class AudioUnitPreviewEngineTests: XCTestCase {
    func testPreviewMasterGainNodeUsesTheSharedRangeAndDecibelScale() {
        let node = PreviewMasterGainNode(masterGain: 0.25)
        XCTAssertEqual(node.masterGain, 1)
        XCTAssertEqual(node.audioNode.globalGain, 0, accuracy: 0.0001)

        node.setMasterGain(8)
        XCTAssertEqual(node.masterGain, 8)
        XCTAssertEqual(node.audioNode.globalGain, PreviewMasterGainNode.decibels(for: 8), accuracy: 0.0001)
    }

    func testEffectChainEngineStartsRebuildsAndStops() async throws {
        guard let delayDescriptor = AudioUnitDiscovery.effects().first(where: {
            $0.name.contains("Delay") && $0.manufacturerName == "Apple"
        }) else {
            throw XCTSkip("AUDelay is not available on this system")
        }
        let delay = try await AudioUnitInstance.instantiate(delayDescriptor)

        let engine = AudioUnitEffectChainPreviewEngine()
        engine.setMasterGain(4)
        engine.setSource(frames: Array(repeating: Float(0.1), count: 4_410), sampleRate: 44_100)
        engine.setChain([delay])
        engine.play()
        XCTAssertTrue(engine.isPlaying)

        // Rebuilding mid-playback must not crash and should resume playback.
        engine.setChain([])
        XCTAssertTrue(engine.isPlaying)

        engine.stop()
        XCTAssertFalse(engine.isPlaying)
        engine.teardown()
    }

    func testInstrumentEngineStartsAndStopsNotes() async throws {
        guard let dlsDescriptor = AudioUnitDiscovery.instruments().first(where: {
            $0.name.contains("DLS") && $0.manufacturerName == "Apple"
        }) else {
            throw XCTSkip("DLSMusicDevice is not available on this system")
        }
        let dls = try await AudioUnitInstance.instantiate(dlsDescriptor)

        let engine = AudioUnitInstrumentPreviewEngine()
        engine.setMasterGain(4)
        engine.setInstrument(dls)
        engine.startNote(pitch: 60, velocity: 100)
        engine.startNote(pitch: 64, velocity: 100)
        engine.stopNote(pitch: 60)
        engine.stopAllNotes()
        engine.teardown()
    }
}
