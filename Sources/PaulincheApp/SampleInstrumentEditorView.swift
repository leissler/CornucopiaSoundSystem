import AppKit
import PaulincheCore
import SwiftUI
import UniformTypeIdentifiers

/// The sample instrument editor: waveform hero, then Region (start/end with
/// trim cropping to exactly that region, and loop), then Tuning, Level and
/// Variance as peer cards.
struct SampleInstrumentEditorView: View {
    @Bindable var model: PaulincheAppModel
    var previewState: InstrumentPreviewState
    var index: Int
    var sample: SampleInstrument

    @State private var startOffsetFrame = 0
    @State private var endFrame = 1
    @State private var loopStartFrame = 0
    @State private var loopEndFrame = 1
    @State private var loopEnabled = false
    @State private var isShowingCrossFadePopover = false
    @State private var crossFadeAlgorithm = LoopCrossFadeAlgorithm.standard
    @State private var crossFadeDurationMilliseconds = 5
    @State private var crossFadeStrengthPercent = 100
    @State private var isDropTargeted = false

    private var cardColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 240, maximum: 380), spacing: Design.Spacing.md, alignment: .top)]
    }

    var body: some View {
        InstrumentEditorContentLayout {
            SampleInstrumentPreviewView(
                previewState: previewState,
                name: sample.name,
                instrumentID: sample.id,
                summary: sample.waveformSummary,
                loop: sample.loop,
                preview: { looped in model.toggleInstrumentPreview(at: index, looped: looped) },
                frames: sample.frames,
                beacons: AuditionableWaveformView.Beacons(
                    startOffset: $startOffsetFrame,
                    end: $endFrame,
                    loopStart: $loopStartFrame,
                    loopEnd: $loopEndFrame,
                    loopEnabled: $loopEnabled,
                    displayedStartOffset: sample.startOffsetFrame,
                    displayedEnd: sample.endFrame ?? sample.metadata.frameCount,
                    displayedLoopStart: sample.loop?.startFrame ?? 0,
                    displayedLoopEnd: sample.loop?.endFrame ?? sample.metadata.frameCount,
                    displayedLoopEnabled: sample.loop != nil,
                    snapLoopDragToZeroCrossings: model.snapLoopDragToZeroCrossings,
                    changedStartOffset: { model.updateSampleStartOffset(at: index, frame: startOffsetFrame) },
                    changedEnd: { model.updateSampleEndFrame(at: index, frame: endFrame) },
                    changedLoop: { applyLoop() }
                )
            )
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                        .background(Color.accentColor.opacity(0.12).clipShape(.rect(cornerRadius: 6)))
                }
            }
            .onDrop(of: [UTType.fileURL, UTType.audio], isTargeted: $isDropTargeted) { providers in
                handleSampleDrop(providers)
            }
        } content: {
            VStack(alignment: .leading, spacing: Design.Spacing.lg) {
                regionCard

                destructiveCard

                LazyVGrid(columns: cardColumns, alignment: .leading, spacing: Design.Spacing.md) {
                    tuningCard

                    InstrumentLevelCard(
                        outputLevel: sample.outputLevel,
                        defaultVolume: sample.defaultVolume,
                        controlSize: .regular,
                        onOutputLevelChanged: { model.updateSampleOutputLevel(at: index, to: $0) }
                    )

                    InstrumentVarianceCard(
                        pitchCents: sample.variance.pitchCents,
                        startOffsetFrames: min(sample.variance.startOffsetFrames, max(0, sample.metadata.frameCount - sample.startOffsetFrame - 1)),
                        volumePercent: sample.variance.volumePercent,
                        startOffsetRange: 0...max(0, sample.metadata.frameCount - sample.startOffsetFrame - 1),
                        startOffsetUnit: "frames",
                        controlSize: .regular,
                        onPitchChanged: { model.updateSampleVariancePitchCents(at: index, to: $0) },
                        onStartOffsetChanged: { model.updateSampleVarianceStartOffset(at: index, to: $0) },
                        onVolumeChanged: { model.updateSampleVarianceVolumePercent(at: index, to: $0) }
                    )
                }
            }
        }
        .onAppear(perform: syncFromSample)
        .onChange(of: sample.id) { _, _ in syncFromSample() }
        .onChange(of: sample.metadata.frameCount) { _, _ in syncFromSample() }
        .onChange(of: sample.startOffsetFrame) { _, _ in syncRegionFromSample() }
        .onChange(of: sample.endFrame) { _, _ in syncRegionFromSample() }
        .onChange(of: sample.loop) { _, _ in syncLoopFromSample() }
    }

    // MARK: Region

    private var regionCard: some View {
        EditorCard(title: "Region") {
            HStack(spacing: Design.Spacing.sm) {
                beaconLabel(Design.Accent.startOffset, "play.fill", "Start")
                Stepper(value: Binding(
                    get: { sample.startOffsetFrame },
                    set: { newValue in
                        startOffsetFrame = newValue
                        model.updateSampleStartOffset(at: index, frame: newValue)
                    }
                ), in: 0...max(0, sample.metadata.frameCount - 1), step: 1) {
                    Text("\(sample.startOffsetFrame)")
                        .font(Design.Typography.value)
                        .foregroundStyle(.secondary)
                }
                Text("frames")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let hint = sampleOffsetHint {
                    SampleOffsetEffectHintView(
                        hint: hint,
                        copyEffect: { copySampleOffsetEffect(hint) },
                        insertEffect: { model.execute(.setSampleOffsetEffect, payload: .integer(sample.startOffsetFrame)) }
                    )
                }

                Divider()
                    .frame(height: 14)

                beaconLabel(Design.Accent.startOffset, "stop.fill", "End")
                Stepper(value: Binding(
                    get: { sample.endFrame ?? sample.metadata.frameCount },
                    set: { newValue in
                        endFrame = newValue
                        model.updateSampleEndFrame(at: index, frame: newValue)
                    }
                ), in: min(sample.metadata.frameCount, sample.clampedStartOffsetFrame + 1)...sample.metadata.frameCount, step: 1) {
                    Text(sample.endFrame.map(String.init) ?? "not set")
                        .font(Design.Typography.value)
                        .foregroundStyle(.secondary)
                }
                if sample.endFrame != nil {
                    Button("Clear") {
                        model.updateSampleEndFrame(at: index, frame: nil)
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Play through to the natural sample end")
                }
                Spacer(minLength: Design.Spacing.md)

                Toggle(isOn: Binding(
                    get: { loopEnabled },
                    set: { enabled in
                        loopEnabled = enabled
                        if enabled {
                            applyLoop()
                        } else {
                            model.clearSampleLoop(at: index)
                        }
                    }
                )) {
                    beaconLabel(Design.Accent.loop, "repeat", "Loop")
                }
                .toggleStyle(.checkbox)

                Button("Clear Loop") {
                    loopEnabled = false
                    model.clearSampleLoop(at: index)
                }
                .buttonStyle(.bordered)
                .disabled(sample.loop == nil && !loopEnabled)
            }

        }
    }

    /// Musically meaningful OCS target rates: Paula's PAL ceiling (period
    /// 124), the period-214 C-4 reference, the MOD C-3 standard, plus the
    /// plain halves in between.
    private static let resampleTargets: [(rate: Double, hint: String?)] = [
        (28_604, "Paula max"),
        (22_050, nil),
        (16_574, "Paula C-4"),
        (11_025, nil),
        (8_363, "MOD C-3"),
    ]

    private func resampleTargetTitle(_ target: (rate: Double, hint: String?)) -> String {
        let rate = AppUnitFormatter.integer(Int(target.rate.rounded()), unit: "Hz")
        guard let hint = target.hint else { return rate }
        return "\(rate) — \(hint)"
    }

    private var destructiveCard: some View {
        EditorCard(title: "Destructive") {
            HStack(spacing: Design.Spacing.sm) {
                Button {
                    model.normalizeSample(at: index)
                } label: {
                    Label("Normalize", systemImage: "arrow.up.right")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(sample.frames.isEmpty)
                .help("Scale the complete sample to full peak")

                Button {
                    model.reverseSample(at: index)
                } label: {
                    Label("Reverse", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(sample.frames.count < 2)
                .help("Reverse the complete sample and mirror its region markers")

                Button {
                    model.fadeSampleOutsideActiveRegion(at: index)
                } label: {
                    Label("Fade", systemImage: "chart.line.downtrend.xyaxis")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(!canFade)
                .help("Fade in before Start and fade out after End")

                Menu {
                    ForEach(Self.resampleTargets, id: \.rate) { target in
                        Button(resampleTargetTitle(target)) {
                            model.resampleSampleInstrument(at: index, toRate: target.rate)
                        }
                        .disabled(abs(sample.metadata.sampleRate - target.rate) < 1)
                    }
                } label: {
                    Label("Resample", systemImage: "waveform.path")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(sample.frames.isEmpty)
                .help("Convert to a lower (or higher) sample rate with mastering-quality SRC. Region and loop markers scale along; lower rates save Chip RAM on OCS export.")

                Button {
                    crossFadeDurationMilliseconds = min(
                        maximumCrossFadeDurationMilliseconds,
                        max(1, crossFadeDurationMilliseconds)
                    )
                    isShowingCrossFadePopover = true
                } label: {
                    Label("Cross-Fade", systemImage: "arrow.triangle.merge")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(!canCrossFade)
                .help("Smooth audio around the loop seam without moving loop points")
                .popover(isPresented: $isShowingCrossFadePopover, arrowEdge: .bottom) {
                    LoopCrossFadePopover(
                        algorithm: $crossFadeAlgorithm,
                        durationMilliseconds: $crossFadeDurationMilliseconds,
                        strengthPercent: $crossFadeStrengthPercent,
                        maximumDurationMilliseconds: maximumCrossFadeDurationMilliseconds,
                        apply: { algorithm, durationMilliseconds, strengthPercent in
                            switch algorithm {
                                case .standard:
                                    model.crossFadeSampleLoop(
                                        at: index,
                                        durationMilliseconds: durationMilliseconds,
                                        strengthPercent: strengthPercent
                                    )
                                case .reverseLoop:
                                    model.bakeReverseSampleLoop(at: index)
                            }
                        }
                    )
                }

                Button {
                    model.applyInstrumentEditorTrim(at: index)
                } label: {
                    Label("Apply Trim", systemImage: "scissors")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(!canTrim)
                .help("Permanently remove material outside the active region")

                Spacer(minLength: 0)

                Button {
                    model.beginEffectChainBake(at: index)
                } label: {
                    Label("Apply Effects…", systemImage: "puzzlepiece.extension")
                }
                .buttonStyle(.bordered)
                .tint(Design.Accent.trim)
                .disabled(sample.frames.isEmpty)
                .help("Bake a chain of AU effects onto this sample")
            }
        }
    }

    // MARK: Tuning

    private var tuningCard: some View {
        EditorCard(title: "Tuning") {
            ParameterControlRow(title: "Key") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        HStack(spacing: Design.Spacing.sm) {
                            tuningKeyPicker
                            tuningResetButton
                            tuningMIDICaptureButton
                            tuningAutoButton
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                            HStack(spacing: Design.Spacing.sm) {
                                tuningKeyPicker
                                tuningResetButton
                            }
                            HStack(spacing: Design.Spacing.sm) {
                                tuningMIDICaptureButton
                                tuningAutoButton
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            IntegerParameterRow(
                title: "Fine",
                value: sample.fineTuneCents,
                range: -100...100,
                unit: "ct",
                controlSize: .regular,
                onChange: { model.updateSampleFineTuneCents(at: index, cents: $0) }
            )
        }
    }

    private var tuningKeyPicker: some View {
        Picker("Tuning Key", selection: Binding(
            get: { sample.rootNote.midiNote },
            set: { model.updateSampleRootNote(at: index, midiNote: $0) }
        )) {
            ForEach(0...127, id: \.self) { midiNote in
                Text(Note(midiNote: midiNote)?.trackerName ?? "\(midiNote)").tag(midiNote)
            }
        }
        .labelsHidden()
        .frame(width: 120, alignment: .leading)
    }

    private var tuningResetButton: some View {
        Button {
            model.updateSampleRootNote(at: index, midiNote: Note(.c, octave: 4).midiNote)
        } label: {
            Image(systemName: "arrow.counterclockwise")
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .accessibilityLabel("Reset tuning key to C-4")
        .help("Reset tuning key to C-4")
    }

    private var tuningMIDICaptureButton: some View {
        MIDIInputCaptureButton(
            model: model,
            title: "MIDI Input",
            prompt: "Play a key to set the tuning root.",
            accessibilityLabel: "Capture tuning key from MIDI input",
            help: "Hold and play a MIDI key to set the tuning root"
        ) { event in
            guard case let .noteOn(note, _) = event else { return nil }
            model.updateSampleRootNote(at: index, midiNote: note.midiNote)
            return note.trackerName
        }
    }

    private var tuningAutoButton: some View {
        Button {
            model.autoDetectSampleRootNote(at: index)
        } label: {
            Label("Auto", systemImage: "wand.and.stars")
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .fixedSize(horizontal: true, vertical: false)
        .disabled(sample.frames.count <= 256 || sample.metadata.sampleRate <= 0)
        .help("Auto-detect tuning key")
    }

    /// A control label tagged with its waveform beacon's colour, so the panel
    /// echoes the handle the control governs.
    private func beaconLabel(_ color: Color, _ systemImage: String, _ title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(color)
            Text(title)
        }
    }

    private var canTrim: Bool {
        model.canTrimSample(at: index)
    }

    private var canFade: Bool {
        model.canFadeSampleOutsideActiveRegion(at: index)
    }

    private var canCrossFade: Bool {
        model.canCrossFadeSampleLoop(at: index)
    }

    private var maximumCrossFadeDurationMilliseconds: Int {
        sample.maximumLoopCrossFadeDurationMilliseconds ?? 1
    }

    private var sampleOffsetHint: SampleOffsetEffectHint? {
        guard sample.startOffsetFrame > 0 else { return nil }
        return SampleOffsetEffectHint(frame: sample.startOffsetFrame)
    }

    private func syncFromSample() {
        syncRegionFromSample()
        syncLoopFromSample()
    }

    private func syncRegionFromSample() {
        let frameCount = max(1, sample.metadata.frameCount)
        startOffsetFrame = min(max(0, sample.startOffsetFrame), max(0, frameCount - 1))
        endFrame = sample.endFrame ?? frameCount
    }

    private func syncLoopFromSample() {
        let frameCount = max(1, sample.metadata.frameCount)
        if let loop = sample.loop {
            loopEnabled = true
            loopStartFrame = min(max(0, loop.startFrame), max(0, frameCount - 1))
            loopEndFrame = min(max(loopStartFrame + 1, loop.endFrame), frameCount)
        } else {
            loopEnabled = false
            loopStartFrame = 0
            loopEndFrame = frameCount
        }
    }

    private func applyLoop() {
        guard loopEnabled, sample.metadata.frameCount > 1 else { return }
        model.updateSampleLoop(at: index, startFrame: loopStartFrame, endFrame: loopEndFrame)
    }

    private func copySampleOffsetEffect(_ hint: SampleOffsetEffectHint) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hint.trackerEntry, forType: .string)
    }

    private func handleSampleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let itemURL = item as? URL {
                url = itemURL
            } else if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = nil
            }
            guard let url else { return }
            Task { @MainActor in
                model.loadSampleFile(url, intoInstrumentAt: index)
            }
        }
        return true
    }
}

/// Keeps the high-frequency preview telemetry below its own SwiftUI
/// invalidation boundary. Starting or advancing a preview must not cause the
/// region and parameter cards to be rebuilt and remeasured.
private struct SampleInstrumentPreviewView: View {
    let previewState: InstrumentPreviewState
    let name: String
    let instrumentID: UUID
    let summary: WaveformSummary
    let loop: SampleLoop?
    let preview: (_ looped: Bool) -> Void
    let frames: [Float]
    let beacons: AuditionableWaveformView.Beacons

    var body: some View {
        AuditionableWaveformView(
            name: name,
            summary: summary,
            loop: loop,
            waveformHeight: 118,
            cornerRadius: Design.Radius.section,
            centerLineOpacity: 0.30,
            playheadProgress: previewState.playheadProgress(for: instrumentID),
            isPreviewing: previewState.isPreviewing(instrumentID),
            isPreviewingLooped: previewState.isLooping(instrumentID),
            supportsOneShot: !frames.isEmpty,
            supportsLooped: loop != nil,
            preview: preview,
            frames: frames,
            beacons: beacons
        )
    }
}

private struct SampleOffsetEffectHint: Equatable {
    var frame: Int

    var effect: EffectCommand {
        EffectCommand.sampleOffset(frame: frame)
    }

    var trackerEntry: String {
        "\(effect.code)\(String(format: "%02X", effect.argument))"
    }

    var compatibleFrame: Int {
        Int(effect.argument) * EffectCommand.sampleOffsetQuantumFrames
    }

    var frameDelta: Int {
        compatibleFrame - frame
    }

    var detailText: String {
        if frameDelta == 0 {
            return "\(trackerEntry) starts at \(AppUnitFormatter.integer(frame, unit: "frames"))."
        }
        let sign = frameDelta > 0 ? "+" : ""
        return "\(trackerEntry) is \(AppUnitFormatter.integer(compatibleFrame, unit: "frames")) (\(sign)\(frameDelta)); Insert stores exact \(frame)."
    }
}

private struct SampleOffsetEffectHintView: View {
    var hint: SampleOffsetEffectHint
    var copyEffect: () -> Void
    var insertEffect: () -> Void

    var body: some View {
        HStack(spacing: Design.Spacing.xs) {
            Label(hint.trackerEntry, systemImage: "number")
                .font(Design.Typography.valueCompact)
                .foregroundStyle(.secondary)
                .help(hint.detailText)

            Button(action: copyEffect) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copy \(hint.trackerEntry)")
            .accessibilityLabel("Copy sample offset effect")

            Button(action: insertEffect) {
                Image(systemName: "arrow.down.to.line.compact")
            }
            .buttonStyle(.borderless)
            .help("Insert exact sample offset at the pattern cursor")
            .accessibilityLabel("Insert sample offset effect at cursor")
        }
        .padding(.horizontal, Design.Spacing.xs)
        .padding(.vertical, 2)
        .background(Color.secondary.opacity(0.10), in: .rect(cornerRadius: Design.Radius.tile))
    }
}

private enum LoopCrossFadeAlgorithm: String, CaseIterable, Identifiable {
    case standard
    case reverseLoop

    var id: Self { self }

    var title: String {
        switch self {
            case .standard:
                "Cross-Fade"
            case .reverseLoop:
                "Reverse Loop"
        }
    }
}

private struct LoopCrossFadePopover: View {
    @Binding var algorithm: LoopCrossFadeAlgorithm
    @Binding var durationMilliseconds: Int
    @Binding var strengthPercent: Int
    var maximumDurationMilliseconds: Int
    var apply: (LoopCrossFadeAlgorithm, Int, Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            Text("Cross-Fade")
                .font(Design.Typography.sectionTitle)
                .foregroundStyle(Design.Accent.trim)

            ParameterControlRow(title: "Algorithm") {
                Picker("Algorithm", selection: $algorithm) {
                    ForEach(LoopCrossFadeAlgorithm.allCases) { algorithm in
                        Text(algorithm.title).tag(algorithm)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            if algorithm == .standard {
                IntegerParameterRow(
                    title: "Duration",
                    value: durationMilliseconds,
                    range: 1...maximumDurationMilliseconds,
                    unit: "ms",
                    onChange: { durationMilliseconds = $0 }
                )

                IntegerParameterRow(
                    title: "Strength",
                    value: strengthPercent,
                    range: 1...100,
                    unit: "%",
                    onChange: { strengthPercent = $0 }
                )
            }

            Divider()

            HStack(spacing: Design.Spacing.sm) {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Apply") {
                    apply(algorithm, durationMilliseconds, strengthPercent)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(Design.Accent.trim)
            }
        }
        .padding(Design.Spacing.md)
        .frame(width: 300)
    }
}
