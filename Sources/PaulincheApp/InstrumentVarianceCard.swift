import SwiftUI

/// Per-trigger humanization: random pitch/volume/start-offset spread applied
/// on every note-on.
struct InstrumentVarianceCard: View {
    var pitchCents: Int
    var startOffsetFrames: Int
    var volumePercent: Int
    var startOffsetRange: ClosedRange<Int>
    var startOffsetTitle = "Start"
    var startOffsetUnit: String
    var bankStartFrames: Int?
    var bankStartRange: ClosedRange<Int> = 0...0
    var scanPhasePercent: Int?
    var controlSize: ControlSize = .small
    var onPitchChanged: (Int) -> Void
    var onStartOffsetChanged: (Int) -> Void
    var onVolumeChanged: (Int) -> Void
    var onBankStartChanged: ((Int) -> Void)?
    var onScanPhaseChanged: ((Int) -> Void)?

    var body: some View {
        EditorCard(title: "Variance") {
            IntegerParameterRow(
                title: "Pitch",
                value: pitchCents,
                range: 0...1_200,
                prefix: "±",
                unit: "ct",
                controlSize: controlSize,
                onChange: onPitchChanged
            )

            IntegerParameterRow(
                title: "Volume",
                value: volumePercent,
                range: 0...100,
                prefix: "±",
                unit: "%",
                controlSize: controlSize,
                onChange: onVolumeChanged
            )

            IntegerParameterRow(
                title: startOffsetTitle,
                value: startOffsetFrames,
                range: startOffsetRange,
                prefix: "0…",
                unit: startOffsetUnit,
                controlSize: controlSize,
                onChange: onStartOffsetChanged
            )
            .help(
                startOffsetTitle == "Wave Phase"
                    ? "Randomizes where playback begins inside the first single-cycle wave."
                    : "Randomizes how many frames later sample playback begins."
            )

            if let bankStartFrames, let onBankStartChanged {
                IntegerParameterRow(
                    title: "Bank Start",
                    value: bankStartFrames,
                    range: bankStartRange,
                    prefix: "±",
                    unit: "frames",
                    controlSize: controlSize,
                    onChange: onBankStartChanged
                )
                .help("Randomizes the starting frame around the programmed Timbre Sweep start on every trigger.")
            }

            if let scanPhasePercent, let onScanPhaseChanged {
                IntegerParameterRow(
                    title: "Scan Phase",
                    value: scanPhasePercent,
                    range: 0...100,
                    prefix: "0…",
                    unit: "%",
                    controlSize: controlSize,
                    onChange: onScanPhaseChanged
                )
                .help("Randomizes the Frame Scan LFO phase by up to this portion of one cycle on every trigger.")
            }
        }
    }
}
