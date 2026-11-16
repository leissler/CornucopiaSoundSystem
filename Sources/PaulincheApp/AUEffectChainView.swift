import PaulincheEngine
import SwiftUI

/// Builds and auditions a chain of AU effects live over the target sample,
/// then bakes the result into the sample's frames. Presented from the sample
/// instrument editor's Region card ("Apply Effects…").
///
/// Editing a slot's parameters (`AudioUnitParameterHostView`) operates on the
/// exact same `AudioUnitInstance` that's attached to the live preview graph,
/// so tweaks are heard immediately, matching the "real-time preview before
/// commit" requirement. Baking instantiates a *separate* set of instances
/// (state-copied from the live ones) for the offline render — an
/// `AVAudioUnit` can only ever belong to one engine at a time.
struct AUEffectChainView: View {
    let context: PaulincheAppModel.PendingEffectChainBake
    let masterGain: Double
    let presetStore: AUChainPresetStore
    var onBake: (_ frames: [Float], _ sampleRate: Double, _ effectCount: Int) -> Void
    var onCancel: () -> Void

    @State private var slots: [AUEffectSlot] = []
    @State private var previewEngine = AudioUnitEffectChainPreviewEngine()
    @State private var pluginWindows = AUPluginWindowManager()
    @State private var isBaking = false
    @State private var bakeError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            header

            AUEffectChainSlotsView(slots: $slots, pluginWindows: pluginWindows, onChange: syncPreviewChain)

            footer

            if let bakeError {
                Text(bakeError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(Design.Spacing.xl)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 420, idealHeight: 520)
        .onAppear {
            previewEngine.setMasterGain(masterGain)
            previewEngine.setSource(frames: context.sample.frames, sampleRate: context.sample.metadata.sampleRate)
        }
        .onChange(of: masterGain) { _, newValue in
            previewEngine.setMasterGain(newValue)
        }
        .onDisappear {
            pluginWindows.closeAll()
            previewEngine.teardown()
        }
    }

    private var header: some View {
        HStack {
            Text("Apply Effects — \(context.sample.name)")
                .font(.title2.weight(.semibold))
            Spacer()
            AUChainPresetControls(
                store: presetStore,
                canSave: !slots.isEmpty,
                makePreset: { chainPreset(named: $0) },
                applyPreset: { applyChainPreset($0) }
            )
            .controlSize(.small)
            Button("Cancel", action: onCancel)
                .keyboardShortcut(.cancelAction)
        }
    }

    /// Effects only — the bake sheet has no instrument slot; presets saved
    /// here load into the AU Studio as pure effect chains too.
    private func chainPreset(named name: String) -> AUChainPreset? {
        guard !slots.isEmpty else { return nil }
        let effectSlots = slots.map {
            AUChainPreset.Slot(descriptor: $0.descriptor, stateData: $0.instance.stateData(), isBypassed: $0.isBypassed)
        }
        return AUChainPreset(name: name, effects: effectSlots)
    }

    /// Applies a preset's effect slots; an instrument slot (from an AU Studio
    /// preset) has no meaning over a sample and is ignored.
    private func applyChainPreset(_ preset: AUChainPreset) {
        Task {
            let loaded = await AUChainPresetLoader.load(preset, includeInstrument: false)
            pluginWindows.closeAll()
            slots = loaded.effects.map {
                AUEffectSlot(descriptor: $0.descriptor, instance: $0.instance, isBypassed: $0.isBypassed)
            }
            syncPreviewChain()
            bakeError = loaded.missingPluginNames.isEmpty
                ? nil
                : "Missing plugins skipped: \(loaded.missingPluginNames.joined(separator: ", "))"
        }
    }

    private var footer: some View {
        HStack(spacing: Design.Spacing.md) {
            if isBaking {
                ProgressView()
                    .controlSize(.small)
            }

            Spacer()

            Button(previewEngine.isPlaying ? "Stop Preview" : "Preview") {
                togglePreview()
            }
            .disabled(slots.isEmpty)

            Button("Bake") {
                bake()
            }
            .buttonStyle(.borderedProminent)
            .disabled(slots.activeInstances.isEmpty || isBaking)
        }
    }

    // MARK: Actions

    private func syncPreviewChain() {
        previewEngine.setChain(slots.activeInstances)
    }

    private func togglePreview() {
        if previewEngine.isPlaying {
            previewEngine.stop()
        } else {
            previewEngine.play()
        }
    }

    private func bake() {
        let chainToBake = slots.filter { !$0.isBypassed }
        guard !chainToBake.isEmpty else { return }

        isBaking = true
        bakeError = nil
        previewEngine.stop()

        let sourceFrames = context.sample.frames
        let sourceSampleRate = context.sample.metadata.sampleRate

        Task {
            do {
                // Fresh, disconnected instances for the offline render —
                // state-copied from the live (auditioned) ones so the bake
                // matches what was just heard.
                var offlineChain: [AudioUnitInstance] = []
                for slot in chainToBake {
                    let offlineInstance = try await AudioUnitInstance.instantiate(slot.descriptor)
                    slot.instance.copyState(to: offlineInstance)
                    offlineChain.append(offlineInstance)
                }
                let result = try await AudioUnitOfflineRenderer.renderEffectChain(
                    frames: sourceFrames,
                    sampleRate: sourceSampleRate,
                    chain: offlineChain
                )
                isBaking = false
                onBake(result.frames, result.sampleRate, chainToBake.count)
            } catch {
                isBaking = false
                bakeError = "Bake failed: \(error.localizedDescription)"
            }
        }
    }
}
