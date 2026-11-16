import PaulincheCore
import PaulincheEngine
import SwiftUI

/// The AU Studio window: the chain (instrument + effects) on the left, render
/// controls and the review of the last bake on the right — everything visible
/// at once instead of the former three-step wizard sheet. Plugin UIs open in
/// their own resizable windows; while this window is open, KONTROL keys and
/// MASCHINE pads play the loaded instrument.
struct AUStudioView: View {
    @Bindable var model: PaulincheAppModel

    var body: some View {
        Group {
            if let studio = model.auStudio {
                AUStudioContentView(model: model, studio: studio)
            } else {
                Color.clear
            }
        }
        .frame(minWidth: 780, minHeight: 500)
        .onAppear {
            model.prepareAUStudio()
        }
        .onDisappear {
            model.closeAUStudio()
        }
    }
}

private struct AUStudioContentView: View {
    @Bindable var model: PaulincheAppModel
    @Bindable var studio: AUStudioModel

    @State private var isShowingInstrumentPicker = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            chainColumn
                .frame(width: 330)
                .padding(Design.Spacing.xl)

            Divider()

            renderColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(Design.Spacing.xl)
        }
        .onAppear {
            studio.setMasterGain(model.masterGain)
        }
        .onChange(of: model.masterGain) { _, newValue in
            studio.setMasterGain(newValue)
        }
        .sheet(isPresented: $isShowingInstrumentPicker) {
            AudioUnitPickerView(title: "Choose Instrument", descriptors: AudioUnitDiscovery.instruments()) { descriptor in
                studio.chooseInstrument(descriptor)
            }
        }
    }

    // MARK: Chain

    private var chainColumn: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            HStack {
                Text("Chain")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                Spacer(minLength: Design.Spacing.md)
                AUChainPresetControls(
                    store: model.auChainPresetStore,
                    canSave: studio.hasInstrument || !studio.effectSlots.isEmpty,
                    makePreset: { studio.chainPreset(named: $0) },
                    applyPreset: { studio.applyChainPreset($0) }
                )
                .controlSize(.small)
            }

            instrumentSlot

            Divider()

            Text("Effects")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)

            AUEffectChainSlotsView(
                slots: $studio.effectSlots,
                pluginWindows: studio.pluginWindows,
                onChange: studio.syncEffectChain
            )

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var instrumentSlot: some View {
        if let descriptor = studio.descriptor {
            VStack(alignment: .leading, spacing: Design.Spacing.md) {
                HStack(spacing: Design.Spacing.md) {
                    Image(systemName: "pianokeys")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(descriptor.name)
                            .font(.headline)
                        Text(descriptor.manufacturerName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if studio.isLoadingInstrument {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                HStack(spacing: Design.Spacing.md) {
                    Button("Open Plugin UI", systemImage: "macwindow") {
                        studio.openInstrumentUI()
                    }
                    .disabled(!studio.hasInstrument)

                    Button("Replace…", systemImage: "arrow.triangle.2.circlepath") {
                        isShowingInstrumentPicker = true
                    }
                }
                .controlSize(.small)
            }
            .padding(Design.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Design.Radius.panel))
        } else {
            VStack(alignment: .leading, spacing: Design.Spacing.md) {
                Label("No instrument loaded.", systemImage: "pianokeys")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Choose Instrument…", systemImage: "plus") {
                    isShowingInstrumentPicker = true
                }
            }
            .padding(Design.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Design.Radius.panel))
        }
    }

    // MARK: Render

    private var renderColumn: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            Text(studio.statusMessage)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                ParameterControlRow(title: "Note") {
                    Picker("Note", selection: $studio.noteMIDINumber) {
                        ForEach(0...127, id: \.self) { midiNote in
                            Text(Note(midiNote: midiNote)?.trackerName ?? "\(midiNote)").tag(midiNote)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 130, alignment: .leading)
                }

                IntegerParameterRow(
                    title: "Velocity",
                    value: Int(studio.velocity),
                    range: 1...127,
                    unit: "",
                    onChange: { studio.velocity = Double($0) }
                )

                ParameterRow(
                    title: "Hold",
                    value: studio.holdSeconds,
                    range: 0.05...5,
                    unit: "s",
                    fractionDigits: 2,
                    defaultValue: 1.0,
                    setValue: { studio.holdSeconds = $0 }
                )
            }

            Text("KONTROL keys and MASCHINE pads play the instrument while this window is open; the last played note becomes the render note.")
                .font(.caption)
                .foregroundStyle(.tertiary)

            HStack(spacing: Design.Spacing.md) {
                Text("Hold to Preview")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Design.Spacing.md)
                    .padding(.vertical, Design.Spacing.sm)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: Design.Radius.section))
                    .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, perform: {}) { isPressing in
                        if isPressing {
                            studio.startPreviewNote()
                        } else {
                            studio.stopPreviewNote()
                        }
                    }

                Button("Render Sample") {
                    studio.render()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!studio.hasInstrument || studio.isRendering)

                if studio.isRendering {
                    ProgressView()
                        .controlSize(.small)
                }

                Spacer(minLength: 0)
            }

            if let renderError = studio.renderError {
                Text(renderError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let result = studio.renderedResult {
                Divider()

                SampleWaveformView(frames: result.frames, cornerRadius: Design.Radius.section)
                    .frame(height: 120)

                HStack(alignment: .firstTextBaseline) {
                    Text("\(AppUnitFormatter.integer(result.frames.count, unit: "frames")) · \(AppUnitFormatter.decimal(Double(result.frames.count) / result.sampleRate, fractionDigits: 2, unit: "s")) · \(AppUnitFormatter.integer(Int(result.sampleRate), unit: "Hz"))")
                        .font(Design.Typography.valueCompact)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: Design.Spacing.md)

                    Button("Create Instrument") {
                        guard let instrument = studio.makeInstrument() else { return }
                        model.commitAUInstrumentRender(instrument)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }

            Spacer(minLength: 0)
        }
    }
}
