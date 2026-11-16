import SwiftUI

/// One integer parameter: label, editable value with unit, stepper. Single
/// line — integers are precise entries, not swept values, so no slider.
struct IntegerParameterRow: View {
    var title: String
    var value: Int
    var range: ClosedRange<Int>
    var prefix: String = ""
    var unit: String
    var controlSize: ControlSize = .small
    var onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: Design.Spacing.xs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: Design.Spacing.sm)

            if !prefix.isEmpty {
                Text(prefix)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 0) {
                TextField(
                    "0",
                    value: Binding(
                        get: { clampedValue },
                        set: { onChange(clamp($0)) }
                    ),
                    formatter: Self.integerFormatter
                )
                .editorNumericFieldStyle(controlSize: controlSize)

                Text(AppUnitFormatter.unitSuffix(unit))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 52, alignment: .leading)
            }
            .fixedSize(horizontal: true, vertical: false)

            Stepper(
                value: Binding(
                    get: { clampedValue },
                    set: { onChange(clamp($0)) }
                ),
                in: range,
                step: 1
            ) {
                EmptyView()
            }
            .labelsHidden()
            .controlSize(controlSize)
        }
    }

    private var clampedValue: Int {
        clamp(value)
    }

    private func clamp(_ candidate: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, candidate))
    }

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.allowsFloats = false
        return formatter
    }()
}
