import SwiftUI

/// One scalar parameter: label and editable value on top, full-width slider
/// below. The stacked layout keeps sliders usable in narrow cards and aligns
/// the value column without hard-coded label widths.
///
/// `displayValue`/`displayRange`/`setDisplayValue` let the text field speak a
/// different unit than the slider (e.g. slider 0…1, field 0…100 %).
/// Double-clicking the label resets to `defaultValue`, if provided.
struct ParameterRow: View {
    var title: String
    var value: Double
    var range: ClosedRange<Double>
    var displayValue: Double? = nil
    var displayRange: ClosedRange<Double>? = nil
    var unit: String = ""
    var fractionDigits: Int = 2
    var defaultValue: Double? = nil
    var controlSize: ControlSize = .small
    var setValue: (Double) -> Void
    var setDisplayValue: ((Double) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Design.Spacing.xs) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        guard let defaultValue else { return }
                        setValue(defaultValue)
                    }

                Spacer(minLength: Design.Spacing.sm)

                HStack(spacing: 0) {
                    TextField(
                        "0",
                        value: Binding(
                            get: { clamp(editableValue, to: editableRange) },
                            set: { editableSetter(clamp($0, to: editableRange)) }
                        ),
                        format: .number.precision(.fractionLength(fractionDigits))
                    )
                    .editorNumericFieldStyle(controlSize: controlSize)

                    Text(AppUnitFormatter.unitSuffix(unit))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .frame(width: 24, alignment: .leading)
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            Slider(value: Binding(get: { value }, set: { setValue($0) }), in: range)
                .controlSize(controlSize)
        }
    }

    private var editableValue: Double { displayValue ?? value }
    private var editableRange: ClosedRange<Double> { displayRange ?? range }
    private var editableSetter: (Double) -> Void { setDisplayValue ?? setValue }

    private func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(range.upperBound, max(range.lowerBound, value))
    }
}

extension ParameterRow {
    /// A fractional parameter displayed and edited as percent.
    static func percent(
        title: String,
        value: Double,
        range: ClosedRange<Double> = 0...1,
        defaultValue: Double? = nil,
        controlSize: ControlSize = .small,
        setValue: @escaping (Double) -> Void
    ) -> ParameterRow {
        ParameterRow(
            title: title,
            value: value,
            range: range,
            displayValue: value * 100,
            displayRange: (range.lowerBound * 100)...(range.upperBound * 100),
            unit: "%",
            fractionDigits: 0,
            defaultValue: defaultValue,
            controlSize: controlSize,
            setValue: setValue,
            setDisplayValue: { setValue($0 / 100) }
        )
    }
}
