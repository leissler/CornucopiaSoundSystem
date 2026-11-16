import PaulincheCore
import SwiftUI

/// Inspector controls for the arrangement position under the cursor. Unlike
/// pattern properties, the repeat count applies only to this order entry, even
/// when another order references the same pattern.
struct OrderInspectorSection: View {
    @Bindable var model: PaulincheAppModel
    @State private var repeatCountDraft = ""
    @FocusState private var isEditingRepeatCount: Bool

    var body: some View {
        LabeledContent("Repeat") {
            HStack(spacing: Design.Spacing.sm) {
                TextField("", text: $repeatCountDraft)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 52)
                    .multilineTextAlignment(.trailing)
                    .font(.system(.body, design: .monospaced))
                    .focused($isEditingRepeatCount)
                    .onSubmit(commitRepeatCount)
                    .onChange(of: isEditingRepeatCount) { _, editing in
                        if !editing { commitRepeatCount() }
                    }

                Stepper(
                    "Repeat",
                    onIncrement: { model.nudgeCurrentOrderRepeatCount(by: 1) },
                    onDecrement: { model.nudgeCurrentOrderRepeatCount(by: -1) }
                )
                .labelsHidden()
            }
        }
        .disabled(!model.hasCurrentOrder)
        .onAppear(perform: sync)
        .onChange(of: model.currentOrderRepeatCount) { _, _ in sync() }
        .onChange(of: model.cursor.order) { _, _ in sync() }
    }

    private func sync() {
        repeatCountDraft = "\(model.currentOrderRepeatCount)"
    }

    private func commitRepeatCount() {
        defer { sync() }
        guard let value = Int(repeatCountDraft.trimmingCharacters(in: .whitespaces)) else { return }
        model.setCurrentOrderRepeatCount(value)
    }
}
