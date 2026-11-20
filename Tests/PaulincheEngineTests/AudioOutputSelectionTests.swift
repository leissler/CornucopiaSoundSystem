import AVFoundation
import AudioToolbox
import CoreAudio
import XCTest
@testable import PaulincheEngine

final class AudioOutputSelectionTests: XCTestCase {
    func testOutputDevicesHaveUniqueUIDsAndIncludeTheDefault() throws {
        let devices = CoreAudioOutputDevices.all()
        guard let defaultID = CoreAudioOutputDevices.defaultOutputDeviceID(), !devices.isEmpty else {
            throw XCTSkip("no audio output device on this machine")
        }
        XCTAssertEqual(Set(devices.map(\.uid)).count, devices.count)
        XCTAssertTrue(devices.contains { $0.deviceID == defaultID })
    }

    func testRegisteredEngineFollowsEverySelection() throws {
        let devices = CoreAudioOutputDevices.all()
        guard let first = devices.first else { throw XCTSkip("no audio output device on this machine") }
        let selection = AudioOutputSelection()
        let engine = AVAudioEngine()
        selection.register(engine, owner: self)

        for device in [first, devices.last ?? first] {
            selection.select(device.deviceID)
            var current = AudioDeviceID(kAudioObjectUnknown)
            var size = UInt32(MemoryLayout<AudioDeviceID>.size)
            let unit = try XCTUnwrap(engine.outputNode.audioUnit)
            XCTAssertEqual(AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &current, &size), noErr)
            XCTAssertEqual(current, device.deviceID)
        }
    }

    func testLateRegistrationStartsOnTheCurrentSelection() {
        let selection = AudioOutputSelection()
        selection.select(42)
        var routed: [AudioDeviceID] = []
        selection.register(owner: self) { routed.append($0) }
        selection.select(43)
        XCTAssertEqual(routed, [42, 43])
    }
}
