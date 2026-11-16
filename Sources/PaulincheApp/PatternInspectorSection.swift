import SwiftUI
import PaulincheCore

/// Inspector controls for the pattern under the cursor's order: an editable
/// name and its length. Both are properties of the pattern itself, so editing
/// them changes every arrangement position that plays this pattern; the
/// hardware surface shows them read-only. The length always lands on a whole
/// bar within [minPatternRows, maxPatternRows] — the stepper nudges by one bar,
/// the field accepts a typed target and snaps it on commit.
struct PatternInspectorSection: View {
    @Bindable var model: PaulincheAppModel
    @State private var nameDraft: String = ""
    @State private var lengthDraft: String = ""
    @FocusState private var isEditingLength: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            LabeledContent("Name") {
                TextField("Pattern", text: $nameDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(commitName)
                    .onChange(of: nameDraft) { _, name in
                        model.renameCurrentPattern(to: name)
                    }
            }

            LabeledContent("Length") {
                HStack(spacing: Design.Spacing.sm) {
                    TextField("", text: $lengthDraft)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 52)
                        .multilineTextAlignment(.trailing)
                        .font(.system(.body, design: .monospaced))
                        .focused($isEditingLength)
                        .onSubmit(commitLength)
                        .onChange(of: isEditingLength) { _, editing in
                            if !editing { commitLength() }
                        }

                    Stepper(
                        "Length",
                        onIncrement: { model.nudgeCurrentPatternLength(bars: 1) },
                        onDecrement: { model.nudgeCurrentPatternLength(bars: -1) }
                    )
                    .labelsHidden()
                }
            }
        }
        .disabled(!model.hasCurrentPattern)
        .onAppear(perform: sync)
        .onChange(of: model.currentPatternName) { _, _ in nameDraft = model.currentPatternName }
        .onChange(of: model.currentPatternLength) { _, _ in syncLength() }
    }

    private func sync() {
        nameDraft = model.currentPatternName
        syncLength()
    }

    private func syncLength() {
        lengthDraft = "\(model.currentPatternLength)"
    }

    private func commitName() {
        model.renameCurrentPattern(to: nameDraft)
    }

    private func commitLength() {
        defer { syncLength() }
        guard let value = Int(lengthDraft.trimmingCharacters(in: .whitespaces)) else { return }
        model.setCurrentPatternLength(value)
    }
}
