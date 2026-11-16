import PaulincheEngine
import SwiftUI

/// The chain-preset menu shared by the AU Studio and the effect-chain bake
/// sheet: load a saved chain, save the current one under a name, delete
/// presets. The caller decides what a preset means in its context (with or
/// without the instrument slot) via `makePreset`/`applyPreset`.
struct AUChainPresetControls: View {
    var store: AUChainPresetStore
    var canSave: Bool
    var makePreset: (String) -> AUChainPreset?
    var applyPreset: (AUChainPreset) -> Void

    @State private var isNamingPreset = false
    @State private var presetName = ""
    @State private var saveError: String?

    var body: some View {
        Menu {
            if store.presets.isEmpty {
                Text("No saved chains")
            } else {
                ForEach(store.presets) { preset in
                    Button(presetTitle(preset)) {
                        applyPreset(preset)
                    }
                }
            }

            Divider()

            Button("Save Chain As…", systemImage: "square.and.arrow.down") {
                presetName = ""
                isNamingPreset = true
            }
            .disabled(!canSave)

            if !store.presets.isEmpty {
                Menu("Delete") {
                    ForEach(store.presets) { preset in
                        Button(preset.name, role: .destructive) {
                            store.delete(preset.id)
                        }
                    }
                }
            }
        } label: {
            Label("Chains", systemImage: "square.stack.3d.up")
        }
        .fixedSize()
        .help("Load, save, or delete AU chain presets (plugins with their current settings).")
        .alert("Save Chain Preset", isPresented: $isNamingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") { saveCurrentChain() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Stores the chain's plugins with their current settings. Saving under an existing name replaces that preset.")
        }
        .alert("Couldn't Save Chain", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func presetTitle(_ preset: AUChainPreset) -> String {
        let effectCount = preset.effects.count
        let effectSummary = effectCount == 0 ? "" : " · \(effectCount) FX"
        return preset.instrument == nil
            ? "\(preset.name)\(effectSummary)"
            : "\(preset.name) · \(preset.instrument?.descriptor.name ?? "")\(effectSummary)"
    }

    private func saveCurrentChain() {
        let name = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let preset = makePreset(name) else { return }
        do {
            try store.save(preset)
        } catch {
            saveError = error.localizedDescription
        }
    }
}
