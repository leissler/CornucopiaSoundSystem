import AVFoundation

/// Realtime preview for the AU Studio: one live `AudioUnitInstance` (a music
/// device) driven polyphonically by note-on/note-off (hardware keybed, pads,
/// or the on-screen preview), optionally followed by a live effect chain
/// (instrument → chain → mixer), so the user can browse patches — and hear
/// them through whatever effects will be baked alongside the instrument —
/// before rendering. Its own small, disposable `AVAudioEngine` — never the
/// realtime playback engine.
///
/// Graph edits (new instrument, new/reordered/bypassed chain) rebuild all
/// connections outright, same philosophy as `AudioUnitEffectChainPreviewEngine`.
@MainActor
public final class AudioUnitInstrumentPreviewEngine {
    private let engine = AVAudioEngine()
    private let masterGainNode = PreviewMasterGainNode()
    private var instance: AudioUnitInstance?
    private var effectNodes: [AVAudioUnit] = []
    private var isEngineRunning = false
    private var activePitches: Set<UInt8> = []

    public init() {
        engine.attach(masterGainNode.audioNode)
        AudioOutputSelection.shared.register(engine, owner: self)
    }

    public func setMasterGain(_ value: Double) {
        masterGainNode.setMasterGain(value)
    }

    /// Attaches `instance` as the live instrument, replacing any previous one.
    /// Keeps the current effect chain, if any — call `setEffectChain(_:)`
    /// separately to change it.
    public func setInstrument(_ instance: AudioUnitInstance) {
        stopAllNotes()
        if let previous = self.instance, engine.attachedNodes.contains(previous.avAudioUnit) {
            engine.disconnectNodeOutput(previous.avAudioUnit)
            engine.detach(previous.avAudioUnit)
        }

        self.instance = instance
        if !engine.attachedNodes.contains(instance.avAudioUnit) {
            engine.attach(instance.avAudioUnit)
        }
        rebuildConnections()
        startEngineIfNeeded()
    }

    /// Rebuilds the chain that follows the instrument: instrument → chain →
    /// mixer. An empty chain routes the instrument straight to the mixer.
    public func setEffectChain(_ instances: [AudioUnitInstance]) {
        for node in effectNodes {
            engine.disconnectNodeOutput(node)
            engine.detach(node)
        }
        effectNodes = instances.map(\.avAudioUnit)
        for node in effectNodes {
            engine.attach(node)
        }
        rebuildConnections()
    }

    private func rebuildConnections() {
        guard let instance else { return }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) else { return }

        engine.disconnectNodeOutput(instance.avAudioUnit)
        for node in effectNodes {
            engine.disconnectNodeOutput(node)
        }
        engine.disconnectNodeOutput(masterGainNode.audioNode)

        var previous: AVAudioNode = instance.avAudioUnit
        for node in effectNodes {
            engine.connect(previous, to: node, format: format)
            previous = node
        }
        engine.connect(previous, to: masterGainNode.audioNode, format: format)
        engine.connect(masterGainNode.audioNode, to: engine.mainMixerNode, format: format)
    }

    private func startEngineIfNeeded() {
        guard !isEngineRunning else { return }
        do {
            try engine.start()
            isEngineRunning = true
        } catch {
            isEngineRunning = false
        }
    }

    public func startNote(pitch: UInt8, velocity: UInt8) {
        guard let instance else { return }
        // A re-struck held pitch gets a clean note-off first so the AU
        // retriggers instead of stacking a stuck duplicate voice.
        if activePitches.contains(pitch) {
            instance.stopNote(pitch: pitch)
        }
        instance.startNote(pitch: pitch, velocity: velocity)
        activePitches.insert(pitch)
    }

    public func stopNote(pitch: UInt8) {
        guard let instance, activePitches.remove(pitch) != nil else { return }
        instance.stopNote(pitch: pitch)
    }

    public func stopAllNotes() {
        if let instance {
            for pitch in activePitches {
                instance.stopNote(pitch: pitch)
            }
        }
        activePitches.removeAll()
    }

    public func teardown() {
        stopAllNotes()
        if isEngineRunning {
            engine.stop()
            isEngineRunning = false
        }
    }
}
