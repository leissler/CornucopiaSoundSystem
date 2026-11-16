import SwiftUI

/// Instrument output level relative to the pattern's default volume.
struct InstrumentLevelCard: View {
    var outputLevel: Double
    var defaultVolume: UInt8
    var controlSize: ControlSize = .small
    var onOutputLevelChanged: (Double) -> Void

    var body: some View {
        EditorCard(title: "Level") {
            ParameterRow.percent(
                title: "Base",
                value: outputLevel,
                controlSize: controlSize,
                setValue: onOutputLevelChanged
            )

            Text("Default pattern volume \(defaultVolume)/64")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
