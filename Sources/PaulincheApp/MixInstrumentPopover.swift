import PaulincheCore
import SwiftUI

/// Combines two sample instruments into a new premixed sample. Presented as a sheet
/// when one instrument is dropped onto another in the Instruments pane.
struct MixInstrumentPopover: View {
    let target: SampleInstrument
    let source: SampleInstrument
    var previewState: InstrumentPreviewState
    var prelisten: (Instrument, Bool) -> Void
    var stopPreview: () -> Void
    var create: (Instrument) -> Void
    var cancel: () -> Void

    @State private var layers: [LayerState]
    @State private var outputName: String
    @State private var outputRoot: Note
    @State private var outputRate: Double
    @State private var normalize = true
    @State private var resultID = UUID()
    /// The rendered mix, recomputed only when the parameters below change — not on every
    /// body eval. Without this the result's ~60 Hz playhead re-ran the whole DSP per frame
    /// and stuttered, while the sources stayed smooth on their stored summaries.
    @State private var cachedMix: SampleInstrument?

    init(
        target: SampleInstrument,
        source: SampleInstrument,
        previewState: InstrumentPreviewState,
        prelisten: @escaping (Instrument, Bool) -> Void,
        stopPreview: @escaping () -> Void,
        create: @escaping (Instrument) -> Void,
        cancel: @escaping () -> Void
    ) {
        self.target = target
        self.source = source
        self.previewState = previewState
        self.prelisten = prelisten
        self.stopPreview = stopPreview
        self.create = create
        self.cancel = cancel
        _layers = State(initialValue: [LayerState(sample: target), LayerState(sample: source)])
        _outputName = State(initialValue: "\(target.name)+\(source.name)")
        _outputRoot = State(initialValue: target.rootNote)
        _outputRate = State(initialValue: max(target.metadata.sampleRate, source.metadata.sampleRate))
    }

    private struct LayerState: Identifiable {
        let id = UUID()
        var sample: SampleInstrument
        var renderNote: Note
        var gainPercent: Double
        var offsetMilliseconds: Double

        init(sample: SampleInstrument) {
            self.sample = sample
            self.renderNote = sample.rootNote
            self.gainPercent = 100
            self.offsetMilliseconds = 0
        }
    }

    private static let sampleRateChoices: [Double] = [8_363, 11_025, 16_000, 22_050, 32_000, 44_100, 48_000]

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            Text("Mix Instruments")
                .font(.title2.weight(.semibold))

            layerSection($layers[0], label: "Target")
            layerSection($layers[1], label: "Source")

            resultCard

            HStack(spacing: Design.Spacing.md) {
                Spacer()
                Button("Cancel", role: .cancel) {
                    stopPreview()
                    cancel()
                }
                .keyboardShortcut(.cancelAction)
                Button("Create") {
                    stopPreview()
                    create(.sample(mixed))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(mixed.frames.isEmpty)
            }
        }
        .padding(Design.Spacing.lg)
        .frame(width: 540)
        .onChange(of: mixParameters, initial: true) { _, _ in
            cachedMix = computeMix()
        }
    }

    private var resultCard: some View {
        EditorCard(title: "Result") {
            ParameterControlRow(title: "Name") {
                TextField("Name", text: $outputName)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(alignment: .bottom, spacing: Design.Spacing.lg) {
                ParameterControlRow(title: "Root") {
                    noteStepper($outputRoot)
                }

                ParameterControlRow(title: "Rate") {
                    Picker("Rate", selection: $outputRate) {
                        ForEach(rateChoices, id: \.self) { rate in
                            Text(AppUnitFormatter.integer(Int(rate), unit: "Hz")).tag(rate)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 130, alignment: .leading)
                }

                Spacer(minLength: 0)

                Toggle("Normalize", isOn: $normalize)
                    .toggleStyle(.checkbox)
                    .font(.caption)
            }

            AuditionableWaveformView(
                name: outputName.isEmpty ? "Mix" : outputName,
                summary: mixed.waveformSummary,
                loop: nil,
                waveformHeight: 54,
                playheadProgress: previewState.playheadProgress(for: resultID),
                isPreviewing: previewState.isPreviewing(resultID),
                isPreviewingLooped: false,
                supportsOneShot: !mixed.frames.isEmpty,
                supportsLooped: false,
                preview: { looped in toggleAudition(.sample(mixed), id: resultID, looped: looped) }
            )
            Text("\(AppUnitFormatter.integer(mixed.frames.count, unit: "frames")) · \(AppUnitFormatter.decimal(mixDurationSeconds, fractionDigits: 2, unit: "s"))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func layerSection(_ layer: Binding<LayerState>, label: String) -> some View {
        let sample = layer.wrappedValue.sample
        EditorCard(title: label) {
            AuditionableWaveformView(
                name: sample.name,
                title: sample.name,
                summary: sample.waveformSummary,
                loop: sample.loop,
                waveformHeight: 40,
                playheadProgress: previewState.playheadProgress(for: sample.id),
                isPreviewing: previewState.isPreviewing(sample.id),
                isPreviewingLooped: previewState.isLooping(sample.id),
                supportsOneShot: !sample.frames.isEmpty,
                supportsLooped: sample.loop != nil,
                preview: { looped in toggleAudition(.sample(sample), id: sample.id, looped: looped) }
            )

            HStack(spacing: Design.Spacing.md) {
                ParameterControlRow(title: "Root") {
                    noteStepper(layer.renderNote)
                }

                Spacer(minLength: 0)

                if sample.loop != nil {
                    Label("Loops to fill", systemImage: "repeat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ParameterRow(
                title: "Volume",
                value: layer.wrappedValue.gainPercent,
                range: 0...100,
                unit: "%",
                fractionDigits: 0,
                defaultValue: 100,
                setValue: { layer.wrappedValue.gainPercent = $0 }
            )

            ParameterRow(
                title: "Offset",
                value: layer.wrappedValue.offsetMilliseconds,
                range: 0...500,
                unit: "ms",
                fractionDigits: 0,
                defaultValue: 0,
                setValue: { layer.wrappedValue.offsetMilliseconds = $0 }
            )
        }
    }

    private func toggleAudition(_ instrument: Instrument, id: UUID, looped: Bool) {
        if previewState.isPreviewing(id), previewState.isLooping(id) == looped {
            stopPreview()
        } else {
            prelisten(instrument, looped)
        }
    }

    private func noteStepper(_ note: Binding<Note>) -> some View {
        Stepper(
            value: Binding(
                get: { note.wrappedValue.midiNote },
                set: { note.wrappedValue = Note(midiNote: min(127, max(0, $0))) ?? note.wrappedValue }
            ),
            in: 0...127
        ) {
            Text(note.wrappedValue.trackerName)
                .font(.system(.body, design: .monospaced))
                .frame(width: 44, alignment: .leading)
        }
        .frame(width: 130)
    }

    // MARK: Derived mix

    private var mixLayers: [SampleMixer.Layer] {
        layers.map { layer in
            SampleMixer.Layer(
                sample: layer.sample,
                renderNote: layer.renderNote,
                gain: layer.gainPercent / 100.0,
                offsetFrames: Int((layer.offsetMilliseconds / 1000.0) * outputRate)
            )
        }
    }

    private var mixed: SampleInstrument {
        cachedMix ?? computeMix()
    }

    private func computeMix() -> SampleInstrument {
        var instrument = SampleMixer.mix(
            layers: mixLayers,
            options: SampleMixer.Options(
                name: outputName.isEmpty ? "Mix" : outputName,
                rootNote: outputRoot,
                sampleRate: outputRate,
                normalize: normalize
            )
        )
        // Stable id so the result's playhead can be tracked across recomputes.
        instrument.id = resultID
        return instrument
    }

    /// Cheap value (no frame copies) identifying everything that affects the render, so
    /// `.onChange` recomputes the cached mix only when the user changes a parameter.
    private var mixParameters: [String] {
        layers.map { "\($0.sample.id) \($0.renderNote.midiNote) \($0.gainPercent) \($0.offsetMilliseconds)" }
            + [outputName, "\(outputRoot.midiNote)", "\(outputRate)", "\(normalize)"]
    }

    private var mixDurationSeconds: Double {
        outputRate > 0 ? Double(mixed.frames.count) / outputRate : 0
    }

    private var rateChoices: [Double] {
        Array(Set(Self.sampleRateChoices + [outputRate])).sorted()
    }
}
