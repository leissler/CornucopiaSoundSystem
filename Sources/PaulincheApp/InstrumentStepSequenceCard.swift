import PaulincheCore
import SwiftUI

struct InstrumentStepSequenceCard: View {
    @Bindable var model: PaulincheAppModel
    let instrumentIndex: Int
    let wavetable: WavetableInstrument

    private var sequence: InstrumentStepSequence { wavetable.synthProgram.stepSequence }

    private func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "Synthesis", bundle: .module, comment: "")
    }

    private func change(_ edit: (inout InstrumentStepSequence) -> Void) {
        var value = sequence
        edit(&value)
        model.updateInstrumentStepSequence(at: instrumentIndex, to: value)
    }

    private func edit(_ id: Int, _ edit: (inout InstrumentStepSequence.Step) -> Void) {
        change { value in
            guard let index = value.steps.firstIndex(where: { $0.id == id }) else { return }
            edit(&value.steps[index])
        }
    }

    var body: some View {
        EditorCard(title: text("Pitch / Volume Sequence"), isOn: Binding(
            get: { sequence.isEnabled }, set: { enabled in change { $0.isEnabled = enabled } }
        )) {
            Text(text("Starts with each note, or at the wavetable body after a PCM attack. Pitch adds to the note; volume scales the envelope. Bank motion stays independent. Synced LFO rates are retained with note-relative phase."))
                .font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: Design.Spacing.md) {
                IntegerParameterRow(title: text("Ticks per Step"), value: sequence.ticksPerStep,
                    range: 1...16, unit: "ticks", onChange: { ticks in change { $0.ticksPerStep = ticks } })
                Toggle(text("Loop Sequence"), isOn: Binding(get: { sequence.loopStart != nil }, set: { enabled in
                    change { $0.loopStart = enabled ? 0 : nil }
                })).toggleStyle(.checkbox)
            }
            if let start = sequence.loopStart {
                IntegerParameterRow(title: text("Loop from Step"), value: start + 1,
                    range: 1...sequence.steps.count, unit: "", onChange: { step in change { $0.loopStart = step - 1 } })
            } else {
                Text(text("Without a loop, the final step holds until the next note."))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(sequence.steps) { step in
                stepRow(step)
            }
            Button(text("Add Step")) { change { $0.appendStep() } }
                .disabled(sequence.steps.count >= InstrumentStepSequence.maxSteps)
            if sequence.isEnabled, WavetableMacroCompiler.sequenceEntryCount(for: wavetable.resolvingBeatSyncedRates(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: model.state.song.speed, groove: model.state.song.groove))) > WavetableMacroCompiler.maxOCSSequenceEntries {
                Label(text("This combination of sequence and LFO loops exceeds the OCS table limit. Shorten the loops or use matching periods."), systemImage: "exclamationmark.triangle")
                    .font(.caption2).foregroundStyle(Design.Accent.warning)
            }
        }
    }

    private func stepRow(_ step: InstrumentStepSequence.Step) -> some View {
        let index = sequence.steps.firstIndex { $0.id == step.id } ?? 0
        return VStack(alignment: .leading, spacing: Design.Spacing.xs) {
            HStack {
                Text(String(format: text("Sequence Step %02d"), index + 1))
                    .font(Design.Typography.valueCompact)
                if sequence.loopStart == index {
                    Image(systemName: "repeat").accessibilityLabel(text("Loop from Step"))
                }
                Spacer()
                stepButton("arrow.up", label: "Move Step Up", disabled: index == 0) { change { $0.moveStep(id: step.id, by: -1) } }
                stepButton("arrow.down", label: "Move Step Down", disabled: index == sequence.steps.count - 1) { change { $0.moveStep(id: step.id, by: 1) } }
                stepButton("minus.circle", label: "Remove Step", disabled: sequence.steps.count == 1) { change { $0.removeStep(id: step.id) } }
            }
            HStack(spacing: Design.Spacing.lg) {
                IntegerParameterRow(title: text("Step Pitch"), value: step.pitch, range: -24...24,
                    unit: "st", onChange: { pitch in edit(step.id) { $0.pitch = pitch } })
                IntegerParameterRow(title: text("Step Volume"), value: step.volume, range: 0...64,
                    unit: "", onChange: { volume in edit(step.id) { $0.volume = volume } })
            }
        }
        .padding(.vertical, Design.Spacing.xs)
    }

    private func stepButton(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless).help(text(label)).accessibilityLabel(text(label)).disabled(disabled)
    }
}
