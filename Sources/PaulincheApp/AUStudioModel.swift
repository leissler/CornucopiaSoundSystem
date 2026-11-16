import PaulincheCore
import PaulincheEngine
import SwiftUI

/// Drives the AU Studio window: hosts an AU instrument with an optional
/// effect chain, plays it live (hardware keybed/pads route in through
/// `PaulincheAppModel.handle`, the on-screen chip as fallback), renders one
/// note offline, and imports the result as a new sample instrument.
/// Multi-sample (multiple key zones) stays out of scope — the data model has
/// one sample per instrument today; this is the single-zone slice a
/// multi-sample feature would build on later.
@MainActor
@Observable
final class AUStudioModel {
    var descriptor: AudioUnitDescriptor?
    var statusMessage = "Choose an AU instrument to play and render."
    var isLoadingInstrument = false

    var noteMIDINumber = 60
    var velocity: Double = 100
    var holdSeconds: Double = 1.0

    /// Effects placed after the instrument: instrument → chain → mixer, both
    /// for live preview and for the final render.
    var effectSlots: [AUEffectSlot] = []

    var isRendering = false
    var renderedResult: AudioUnitBakeResult?
    var renderError: String?

    @ObservationIgnored private(set) var liveInstance: AudioUnitInstance?
    @ObservationIgnored private let previewEngine = AudioUnitInstrumentPreviewEngine()
    /// Plugin UIs (instrument and effect slots) live in their own resizable
    /// windows; the studio closes them whenever their instances die.
    @ObservationIgnored let pluginWindows = AUPluginWindowManager()
    /// The pitch the on-screen hold-to-preview chip is currently sounding —
    /// captured at press so a mid-hold render-note change cannot orphan it.
    @ObservationIgnored private var heldPreviewPitch: UInt8?

    var note: Note {
        Note(midiNote: noteMIDINumber) ?? Note(.c, octave: 4)
    }

    var hasInstrument: Bool { liveInstance != nil }

    func setMasterGain(_ value: Double) {
        previewEngine.setMasterGain(value)
    }

    func chooseInstrument(_ descriptor: AudioUnitDescriptor) {
        self.descriptor = descriptor
        isLoadingInstrument = true
        if let liveInstance {
            pluginWindows.close(liveInstance)
        }
        Task {
            do {
                let instance = try await AudioUnitInstance.instantiate(descriptor)
                liveInstance = instance
                previewEngine.setInstrument(instance)
                isLoadingInstrument = false
                statusMessage = "Play \(descriptor.name) on the keys or pads, then render."
                openInstrumentUI()
            } catch {
                isLoadingInstrument = false
                statusMessage = "Couldn't load \(descriptor.name): \(error.localizedDescription)"
            }
        }
    }

    func openInstrumentUI() {
        guard let liveInstance, let descriptor else { return }
        pluginWindows.open(liveInstance, title: "\(descriptor.name) — \(descriptor.manufacturerName)")
    }

    // MARK: Live playing

    /// Hardware keybed/pad note-on. The played note also becomes the render
    /// note, so "render what I just auditioned" needs no extra picking.
    func playNote(_ note: Note, velocity: UInt8) {
        guard hasInstrument else { return }
        previewEngine.startNote(pitch: UInt8(note.midiNote), velocity: velocity)
        noteMIDINumber = note.midiNote
    }

    func stopNote(_ note: Note) {
        previewEngine.stopNote(pitch: UInt8(note.midiNote))
    }

    func startPreviewNote() {
        guard hasInstrument else { return }
        let pitch = UInt8(noteMIDINumber)
        heldPreviewPitch = pitch
        previewEngine.startNote(pitch: pitch, velocity: UInt8(velocity))
    }

    func stopPreviewNote() {
        guard let heldPreviewPitch else { return }
        previewEngine.stopNote(pitch: heldPreviewPitch)
        self.heldPreviewPitch = nil
    }

    /// Re-syncs the live preview graph after the effect chain changes (add,
    /// remove, reorder, bypass) — called by `AUEffectChainSlotsView`.
    func syncEffectChain() {
        previewEngine.setEffectChain(effectSlots.activeInstances)
    }

    // MARK: Render

    func render() {
        guard let descriptor, let liveInstance else { return }
        previewEngine.stopAllNotes()
        isRendering = true
        renderError = nil

        let pitch = UInt8(noteMIDINumber)
        let renderVelocity = UInt8(velocity)
        let hold = holdSeconds
        let effectsToBake = effectSlots.filter { !$0.isBypassed }

        Task {
            do {
                // Fresh, disconnected instances for the offline render —
                // state-copied from the live (auditioned) ones so the bake
                // matches the instrument patch and effect settings just heard.
                let offlineInstance = try await AudioUnitInstance.instantiate(descriptor)
                liveInstance.copyState(to: offlineInstance)

                var offlineEffects: [AudioUnitInstance] = []
                for slot in effectsToBake {
                    let offlineEffect = try await AudioUnitInstance.instantiate(slot.descriptor)
                    slot.instance.copyState(to: offlineEffect)
                    offlineEffects.append(offlineEffect)
                }

                let result = try await AudioUnitOfflineRenderer.renderInstrumentNote(
                    instrument: offlineInstance,
                    effects: offlineEffects,
                    pitch: pitch,
                    velocity: renderVelocity,
                    holdSeconds: hold,
                    sampleRate: 44_100
                )
                renderedResult = result
                isRendering = false
                let effectSuffix = effectsToBake.isEmpty ? "" : " through \(effectsToBake.count) effect\(effectsToBake.count == 1 ? "" : "s")"
                statusMessage = "Rendered \(AppUnitFormatter.integer(result.frames.count, unit: "frames"))\(effectSuffix)."
            } catch {
                isRendering = false
                renderError = "Render failed: \(error.localizedDescription)"
            }
        }
    }

    // MARK: Chain presets

    /// Snapshot of the whole chain — instrument patch plus effect settings —
    /// as a savable preset. Nil while nothing is loaded.
    func chainPreset(named name: String) -> AUChainPreset? {
        let instrumentSlot: AUChainPreset.Slot? = if let descriptor, let liveInstance {
            AUChainPreset.Slot(descriptor: descriptor, stateData: liveInstance.stateData())
        } else {
            nil
        }
        let effectSlotsSnapshot = effectSlots.map {
            AUChainPreset.Slot(descriptor: $0.descriptor, stateData: $0.instance.stateData(), isBypassed: $0.isBypassed)
        }
        guard instrumentSlot != nil || !effectSlotsSnapshot.isEmpty else { return nil }
        return AUChainPreset(name: name, instrument: instrumentSlot, effects: effectSlotsSnapshot)
    }

    func applyChainPreset(_ preset: AUChainPreset) {
        isLoadingInstrument = preset.instrument != nil
        statusMessage = "Loading \(preset.name)…"
        Task {
            let loaded = await AUChainPresetLoader.load(preset, includeInstrument: true)
            pluginWindows.closeAll()
            if let instrument = loaded.instrument, let instrumentSlot = preset.instrument {
                descriptor = instrumentSlot.descriptor
                liveInstance = instrument
                previewEngine.setInstrument(instrument)
            }
            effectSlots = loaded.effects.map {
                AUEffectSlot(descriptor: $0.descriptor, instance: $0.instance, isBypassed: $0.isBypassed)
            }
            syncEffectChain()
            isLoadingInstrument = false
            if loaded.missingPluginNames.isEmpty {
                statusMessage = "Loaded chain \(preset.name)."
            } else {
                statusMessage = "Loaded \(preset.name) — missing plugins skipped: \(loaded.missingPluginNames.joined(separator: ", "))."
            }
            if loaded.instrument != nil {
                openInstrumentUI()
            }
        }
    }

    func makeInstrument() -> Instrument? {
        guard let renderedResult, let descriptor else { return nil }
        let sample = SampleInstrument(
            name: "\(descriptor.name) \(note.trackerName)",
            metadata: SampleMetadata(frameCount: renderedResult.frames.count, sampleRate: renderedResult.sampleRate, channelCount: 1),
            frames: renderedResult.frames,
            rootNote: note
        )
        return .sample(sample)
    }

    func teardown() {
        pluginWindows.closeAll()
        previewEngine.teardown()
    }
}
