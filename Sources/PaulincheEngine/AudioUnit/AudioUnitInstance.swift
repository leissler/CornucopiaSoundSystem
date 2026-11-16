import AppKit
import AudioToolbox
import AVFoundation
import CoreAudioKit

public enum AudioUnitHostError: Error, Sendable {
    case unsupportedFormat
    case renderFailed
}

/// A live, instantiated AudioUnit — effect or instrument. Thin wrapper around
/// `AVAudioUnit` exposing the pieces both the live-preview engine and the
/// offline renderer need: the underlying `AUAudioUnit`, state copying (to
/// carry a live-tweaked patch into a fresh offline-render instance, since a
/// single `AVAudioUnit` can only ever belong to one engine graph), and
/// custom-view hosting.
///
/// `@unchecked Sendable`: instances are created and driven from one actor at
/// a time in this app's usage (never touched concurrently from two places),
/// but `AVAudioUnit`/`AUAudioUnit` predate Swift concurrency annotations.
public final class AudioUnitInstance: @unchecked Sendable {
    public let descriptor: AudioUnitDescriptor
    public let avAudioUnit: AVAudioUnit
    public var auAudioUnit: AUAudioUnit { avAudioUnit.auAudioUnit }

    private init(descriptor: AudioUnitDescriptor, avAudioUnit: AVAudioUnit) {
        self.descriptor = descriptor
        self.avAudioUnit = avAudioUnit
    }

    public static func instantiate(_ descriptor: AudioUnitDescriptor) async throws -> AudioUnitInstance {
        let unit = try await AVAudioUnit.instantiate(with: descriptor.makeComponentDescription(), options: [])
        return AudioUnitInstance(descriptor: descriptor, avAudioUnit: unit)
    }

    /// Copies this instance's parameter/patch state onto another instance of
    /// the *same* component — used to carry a live-auditioned setup into a
    /// fresh offline-render instance so the baked result matches what was
    /// heard, without the offline instance ever sharing an engine with the
    /// live one.
    public func copyState(to other: AudioUnitInstance) {
        other.auAudioUnit.fullState = auAudioUnit.fullState
    }

    /// The AU's `fullState` as a binary property list — the persistable form
    /// chain presets store. Nil when the AU exposes no state.
    public func stateData() -> Data? {
        guard let fullState = auAudioUnit.fullState else { return nil }
        return try? PropertyListSerialization.data(fromPropertyList: fullState, format: .binary, options: 0)
    }

    /// Restores state captured by `stateData()` onto this (same-component)
    /// instance. Silently ignores nil/undecodable data — a preset without
    /// state simply plays the AU's own default patch.
    public func applyStateData(_ data: Data?) {
        guard let data,
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let state = plist as? [String: Any]
        else { return }
        auAudioUnit.fullState = state
    }

    public func requestViewController() async -> NSViewController? {
        await withCheckedContinuation { continuation in
            auAudioUnit.requestViewController { viewController in
                continuation.resume(returning: viewController)
            }
        }
    }
}

extension AudioUnitInstance {
    /// Sends a MIDI note-on. Prefers the `AVAudioUnitMIDIInstrument`
    /// convenience API, which `AVAudioUnit.instantiate` returns automatically
    /// for `kAudioUnitType_MusicDevice` components; falls back to a raw
    /// `scheduleMIDIEventBlock` call for the rare AU that doesn't subtype.
    public func startNote(pitch: UInt8, velocity: UInt8, channel: UInt8 = 0) {
        if let midiInstrument = avAudioUnit as? AVAudioUnitMIDIInstrument {
            midiInstrument.startNote(pitch, withVelocity: velocity, onChannel: channel)
        } else {
            sendMIDI(status: 0x90 | (channel & 0x0F), data1: pitch, data2: velocity)
        }
    }

    public func stopNote(pitch: UInt8, channel: UInt8 = 0) {
        if let midiInstrument = avAudioUnit as? AVAudioUnitMIDIInstrument {
            midiInstrument.stopNote(pitch, onChannel: channel)
        } else {
            sendMIDI(status: 0x80 | (channel & 0x0F), data1: pitch, data2: 0)
        }
    }

    private func sendMIDI(status: UInt8, data1: UInt8, data2: UInt8) {
        guard let block = auAudioUnit.scheduleMIDIEventBlock else { return }
        let bytes: [UInt8] = [status, data1, data2]
        bytes.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return }
            block(AUEventSampleTimeImmediate, 0, 3, base)
        }
    }
}
