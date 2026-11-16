import PaulincheEngine
import SwiftUI

/// Add/reorder/bypass/edit UI for an AU effect chain. Owns none of the chain
/// state beyond its own transient sheet-presentation flags — `slots` is a
/// binding into the caller's model, and every mutation calls `onChange` so
/// the caller can re-sync whatever it drives with the active chain (a live
/// preview engine, an offline bake, or both). Shared by the effect-chain bake
/// sheet (story A) and the instrument import assistant's post-instrument
/// chain (story B).
struct AUEffectChainSlotsView: View {
    @Binding var slots: [AUEffectSlot]
    /// Owned by the presenting context (bake sheet, import assistant), which
    /// closes all plugin windows in its own teardown.
    let pluginWindows: AUPluginWindowManager
    var onChange: () -> Void

    @State private var isShowingPicker = false
    @State private var loadError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            if slots.isEmpty {
                ContentUnavailableView(
                    "No Effects Yet",
                    systemImage: "puzzlepiece.extension",
                    description: Text("Add an AU effect to start building a chain.")
                )
                .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                List {
                    ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                        row(slot, index: index)
                    }
                }
                .listStyle(.inset)
                .frame(minHeight: 120, maxHeight: 220)
            }

            HStack(spacing: Design.Spacing.md) {
                Button {
                    isShowingPicker = true
                } label: {
                    Label("Add Effect", systemImage: "plus")
                }

                if let loadError {
                    Text(loadError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .sheet(isPresented: $isShowingPicker) {
            AudioUnitPickerView(title: "Add Effect", descriptors: AudioUnitDiscovery.effects()) { descriptor in
                addEffect(descriptor)
            }
        }
    }

    private func row(_ slot: AUEffectSlot, index: Int) -> some View {
        HStack(spacing: Design.Spacing.sm) {
            Toggle(isOn: enabledBinding(for: slot)) {
                EmptyView()
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            .help(slot.isBypassed ? "Enable" : "Bypass")

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.descriptor.name)
                Text(slot.descriptor.manufacturerName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .opacity(slot.isBypassed ? 0.4 : 1)

            Spacer()

            Button {
                moveSlot(index, by: -1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)
            .help("Move up")

            Button {
                moveSlot(index, by: 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(index == slots.count - 1)
            .help("Move down")

            Button("Edit…") {
                pluginWindows.open(slot.instance, title: windowTitle(for: slot))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                removeSlot(at: index)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remove")
        }
        .padding(.vertical, 2)
    }

    private func windowTitle(for slot: AUEffectSlot) -> String {
        "\(slot.descriptor.name) — \(slot.descriptor.manufacturerName)"
    }

    /// Checked = active (not bypassed) — the checkbox reads more intuitively
    /// as "this effect is on" than as "this effect is bypassed".
    private func enabledBinding(for slot: AUEffectSlot) -> Binding<Bool> {
        Binding(
            get: { !(slots.first { $0.id == slot.id }?.isBypassed ?? false) },
            set: { newValue in
                guard let index = slots.firstIndex(where: { $0.id == slot.id }) else { return }
                slots[index].isBypassed = !newValue
                onChange()
            }
        )
    }

    private func addEffect(_ descriptor: AudioUnitDescriptor) {
        Task {
            do {
                let instance = try await AudioUnitInstance.instantiate(descriptor)
                slots.append(AUEffectSlot(descriptor: descriptor, instance: instance))
                onChange()
            } catch {
                loadError = "Couldn't load \(descriptor.name): \(error.localizedDescription)"
            }
        }
    }

    private func moveSlot(_ index: Int, by offset: Int) {
        let target = index + offset
        guard slots.indices.contains(target) else { return }
        slots.swapAt(index, target)
        onChange()
    }

    private func removeSlot(at index: Int) {
        guard slots.indices.contains(index) else { return }
        pluginWindows.close(slots[index].instance)
        slots.remove(at: index)
        onChange()
    }
}
