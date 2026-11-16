import SwiftUI
import PaulincheCore
import PaulincheControl

struct SettingsView: View {
    @Bindable var model: PaulincheAppModel
    @State private var selection: Category? = .general

    var body: some View {
        NavigationSplitView {
            List(Category.allCases, selection: $selection) { category in
                Label(category.title, systemImage: category.symbol)
                    .tag(category)
            }
            .navigationSplitViewColumnWidth(min: 168, ideal: 184, max: 240)
        } detail: {
            Form {
                switch selection ?? .general {
                    case .general:
                        GeneralSettingsPane(model: model)
                    case .audio:
                        AudioSettingsPane(model: model)
                    case .pattern:
                        PatternSettingsPane(model: model)
                    case .instruments:
                        InstrumentSettingsPane(model: model)
                    case .metering:
                        MeteringSettingsPane(model: model)
                }
            }
            .formStyle(.grouped)
            .navigationTitle((selection ?? .general).title)
        }
        .frame(minWidth: 640, idealWidth: 720, maxWidth: .infinity, minHeight: 440, idealHeight: 520, maxHeight: .infinity)
    }

    enum Category: String, CaseIterable, Identifiable {
        case general
        case audio
        case pattern
        case instruments
        case metering

        var id: Self { self }

        var title: String {
            switch self {
                case .general: "General"
                case .audio: "Audio"
                case .pattern: "Pattern"
                case .instruments: "Instruments"
                case .metering: "Metering"
            }
        }

        var symbol: String {
            switch self {
                case .general: "gearshape"
                case .audio: "speaker.wave.2"
                case .pattern: "square.grid.3x3"
                case .instruments: "pianokeys"
                case .metering: "waveform.path"
            }
        }
    }
}

// MARK: - Panes

private struct GeneralSettingsPane: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Section {
            Toggle("Autosave on Quit", isOn: $model.autosaveEnabled)
            Toggle("Autoload Last Song", isOn: $model.autoloadEnabled)
        } header: {
            Text("Projects")
        } footer: {
            Text("Autoload reopens the most recent song when the app launches.")
        }
    }
}

private struct AudioSettingsPane: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Section {
            SettingsSliderRow(
                title: "Stereo Separation",
                value: $model.stereoSeparation,
                range: 0...1,
                step: 0.05,
                leadingLabel: "Mono",
                trailingLabel: "Wide",
                valueLabel: AppUnitFormatter.integer(Int((model.stereoSeparation * 100).rounded()), unit: "%")
            )
        } header: {
            Text("Stereo")
        }

        Section {
            SettingsSliderRow(
                title: "Master Gain",
                value: $model.masterGain,
                range: 1...8,
                step: 0.1,
                valueLabel: gainLabel(model.masterGain)
            )
            SettingsSliderRow(
                title: "Wavetable Level",
                value: $model.wavetableHeadroom,
                range: 0...1,
                step: 0.05,
                leadingLabel: "Quiet",
                trailingLabel: "Full",
                valueLabel: model.wavetableHeadroom > 0
                    ? gainLabel(model.wavetableHeadroom)
                    : AppUnitFormatter.measured("−∞", unit: "dB")
            )
        } header: {
            Text("Levels")
        } footer: {
            Text("Wavetable Level trims the shared synth bus; instrument Level balances individual sounds. Master Gain sets the overall output.")
        }
    }

    private func gainLabel(_ gain: Double) -> String {
        AppUnitFormatter.decimal(20 * log10(gain), fractionDigits: 1, unit: "dB", alwaysShowsSign: true)
    }
}

private struct PatternSettingsPane: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Section {
            Toggle("Show Ghost Flags", isOn: $model.showPatternGhostFlags)

            Picker("Channel Separation", selection: $model.patternChannelSeparationStyle) {
                ForEach(PatternChannelSeparationStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Display")
        }

        Section {
            Toggle("Step Edit Overwrites Cells", isOn: $model.stepEditOverwritesExistingCells)

            Stepper(value: $model.patternPageStep, in: 1...64, step: 1) {
                LabeledContent("Page Step") {
                    Text(AppUnitFormatter.integer(model.patternPageStep, unit: "Rows"))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Editing")
        }
    }
}

private struct InstrumentSettingsPane: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Section {
            Toggle("Snap Loop Drag to Zero Crossings", isOn: $model.snapLoopDragToZeroCrossings)
        } header: {
            Text("Sample Editing")
        } footer: {
            Text("Loop points snap to the nearest zero crossing while dragging, avoiding clicks.")
        }

        Section {
            Toggle(
                "Flash Instrument Buttons During Playback",
                isOn: $model.flashInstrumentButtonsDuringPlayback
            )
        } header: {
            Text("Hardware Play Feedback")
        } footer: {
            Text("MASCHINE pads always mirror held MIDI notes. This optional layer briefly flashes the corresponding A–H instrument shortcut on an attack.")
        }
    }
}

private struct MeteringSettingsPane: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Section {
            SettingsSliderRow(
                title: "Peak Hold",
                value: $model.meterHoldSeconds,
                range: 0...2,
                step: 0.05,
                leadingLabel: "Off",
                trailingLabel: AppUnitFormatter.integer(2, unit: "s"),
                valueLabel: model.meterHoldSeconds == 0
                    ? "Off"
                    : AppUnitFormatter.integer(Int((model.meterHoldSeconds * 1000).rounded()), unit: "ms")
            )
            SettingsSliderRow(
                title: "Level Fall",
                value: $model.meterFallSeconds,
                range: AudioMeterBallistics.levelFallSecondsRange,
                step: 0.01,
                leadingLabel: "Instant",
                trailingLabel: "Slow",
                valueLabel: model.meterFallSeconds == 0
                    ? "Instant"
                    : AppUnitFormatter.integer(
                        Int((model.meterFallSeconds * 1000).rounded()),
                        unit: "ms"
                    )
            )
        } header: {
            Text("Level Meters")
        } footer: {
            Text("Level Fall is the time any displayed level takes to sink to silence; Instant follows the next raw sample without a release tail. It applies equally to on-screen and hardware meters.")
        }

        Section {
            SettingsSliderRow(
                title: "Phosphor Persistence",
                value: $model.phosphorPersistenceSeconds,
                range: 0...2,
                step: 0.05,
                leadingLabel: "Off",
                trailingLabel: AppUnitFormatter.integer(2, unit: "s"),
                valueLabel: model.phosphorPersistenceSeconds == 0
                    ? "Off"
                    : AppUnitFormatter.integer(
                        Int((model.phosphorPersistenceSeconds * 1000).rounded()),
                        unit: "ms"
                    )
            )
        } header: {
            Text("Oscilloscope")
        } footer: {
            Text("How long the phosphor trace glows after the waveform has moved on. Off shows only the current frame; longer values build up a richer afterglow.")
        }

        Section {
            Picker("Channel Meter", selection: $model.controlSurfaceMeterStyle) {
                Text("Off").tag(ControlSurfaceMeterStyle.off)
                Text("F1–F4 LEDs").tag(ControlSurfaceMeterStyle.functionKeys)
                Text("Aurora Touch Strip").tag(ControlSurfaceMeterStyle.auroraStrip)
            }
            .pickerStyle(.radioGroup)
        } header: {
            Text("Hardware Surface")
        } footer: {
            Text("Aurora divides the touch-strip LEDs into four rainbow channel meters while preserving a bright touch-position marker.")
        }
    }
}

// MARK: - Reusable row

/// A labelled slider row with an optional min/max caption pair and a fixed-width
/// monospaced value readout, so every slider across the settings reads the same.
private struct SettingsSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var leadingLabel: String? = nil
    var trailingLabel: String? = nil
    let valueLabel: String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                if let leadingLabel {
                    Text(leadingLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Slider(value: $value, in: range, step: step)
                if let trailingLabel {
                    Text(trailingLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(valueLabel)
                    .font(.system(.body, design: .monospaced).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 72, alignment: .trailing)
            }
        }
    }
}
