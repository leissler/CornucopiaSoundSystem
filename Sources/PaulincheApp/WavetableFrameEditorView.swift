import PaulincheCore
import SwiftUI

/// A direct, frame-oriented editor for custom wavetable banks. Persistent
/// mutations stay in PaulincheAppModel; this view only owns ephemeral editing
/// state such as selection, clipboard, tool, and stable tile identities.
struct WavetableFrameEditorView: View {
    @Bindable var model: PaulincheAppModel
    let index: Int
    let wavetable: WavetableInstrument

    @State private var selectedFrame = 0
    @State private var frameIDs: [UUID] = []
    @State private var copiedFrame: [Float]?
    @State private var drawTool = WavetableDrawTool.pencil
    @State private var amplitudeGrid = WavetableAmplitudeGrid.free

    private var selectedSamples: [Float] {
        WavetableEditor.frame(at: selectedFrame, in: wavetable) ?? []
    }

    private var canAddFrame: Bool {
        wavetable.frameCount < WavetableInstrument.maxFrameCount
    }

    private var canMorphToNext: Bool {
        selectedFrame < wavetable.frameCount - 1 && canAddFrame
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            drawingToolbar

            WavetableDrawingCanvas(
                samples: selectedSamples,
                tool: drawTool,
                amplitudeGrid: amplitudeGrid,
                beginDrawing: { model.beginWavetableFrameDrawing(at: index) },
                updateDrawing: { samples in
                    model.updateWavetableFrameDrawing(
                        at: index,
                        frameIndex: selectedFrame,
                        samples: samples
                    )
                },
                endDrawing: { model.endWavetableFrameDrawing() }
            )
            .frame(minHeight: 210, idealHeight: 245, maxHeight: 290)

            operationToolbar

            Divider()

            frameTimeline

            HStack(spacing: Design.Spacing.sm) {
                Label("Drag in the canvas to edit the selected single-cycle frame.", systemImage: "cursorarrow.motionlines")
                Spacer(minLength: Design.Spacing.md)
                Text("Bank limit: \(WavetableInstrument.maxFrameCount)\u{202F}frames")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(Design.Spacing.md)
        .background(.background.opacity(0.34), in: .rect(cornerRadius: Design.Radius.section))
        .overlay {
            RoundedRectangle(cornerRadius: Design.Radius.section)
                .stroke(.quaternary, lineWidth: 1)
        }
        .onAppear {
            synchronizeFrameIDs(reset: true)
        }
        .onChange(of: wavetable.id) {
            synchronizeFrameIDs(reset: true)
        }
        .onChange(of: wavetable.frameCount) {
            synchronizeFrameIDs(reset: false)
        }
        .onDisappear {
            model.endWavetableFrameDrawing()
        }
    }

    private var drawingToolbar: some View {
        HStack(spacing: Design.Spacing.md) {
            Picker("Drawing Tool", selection: $drawTool) {
                ForEach(WavetableDrawTool.allCases) { tool in
                    Label(tool.title, systemImage: tool.systemImage)
                        .tag(tool)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 250)
            .help("Choose freehand drawing, a straight line, or a zero-amplitude eraser.")

            Picker("Amplitude Grid", selection: $amplitudeGrid) {
                ForEach(WavetableAmplitudeGrid.allCases) { grid in
                    Text(grid.title).tag(grid)
                }
            }
            .frame(width: 120)
            .help("Snap drawn amplitudes to a fixed grid.")

            Spacer(minLength: Design.Spacing.md)

            VStack(alignment: .trailing, spacing: 1) {
                Text("FRAME \(selectedFrame + 1) / \(wavetable.frameCount)")
                    .font(Design.Typography.valueCompact)
                    .foregroundStyle(.primary)
                Text("\(wavetable.frameSize)\u{202F}samples")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .accessibilityElement(children: .combine)
        }
    }

    private var operationToolbar: some View {
        HStack(spacing: Design.Spacing.sm) {
            controlGroup {
                iconButton("Previous Frame", systemImage: "chevron.left", isEnabled: selectedFrame > 0) {
                    selectFrame(selectedFrame - 1)
                }
                iconButton("Next Frame", systemImage: "chevron.right", isEnabled: selectedFrame < wavetable.frameCount - 1) {
                    selectFrame(selectedFrame + 1)
                }
            }

            controlGroup {
                iconButton("Insert Blank Frame", systemImage: "plus", isEnabled: canAddFrame) {
                    insertBlankFrame()
                }
                iconButton("Duplicate Frame", systemImage: "plus.square.on.square", isEnabled: canAddFrame) {
                    duplicateFrame()
                }
                iconButton("Delete Frame", systemImage: "trash", isEnabled: wavetable.frameCount > 1) {
                    deleteFrame()
                }
            }

            controlGroup {
                iconButton("Move Frame Left", systemImage: "arrow.left.to.line", isEnabled: selectedFrame > 0) {
                    moveFrame(to: selectedFrame - 1)
                }
                iconButton("Move Frame Right", systemImage: "arrow.right.to.line", isEnabled: selectedFrame < wavetable.frameCount - 1) {
                    moveFrame(to: selectedFrame + 1)
                }
            }

            controlGroup {
                iconButton("Copy Frame", systemImage: "doc.on.doc", isEnabled: !selectedSamples.isEmpty) {
                    copiedFrame = selectedSamples
                }
                iconButton("Paste Frame", systemImage: "doc.on.clipboard", isEnabled: copiedFrame != nil) {
                    guard let copiedFrame else { return }
                    _ = model.replaceWavetableFrame(
                        at: index,
                        frameIndex: selectedFrame,
                        samples: copiedFrame,
                        status: "Pasted wavetable frame"
                    )
                }
            }

            Menu {
                ForEach(WavetableFrameShape.allCases, id: \.self) { shape in
                    Button(shape.title, systemImage: shape.systemImage) {
                        _ = model.generateWavetableFrame(at: index, frameIndex: selectedFrame, shape: shape)
                    }
                }
            } label: {
                Label("Generate", systemImage: "waveform.path.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Replace the selected frame with a generated shape.")

            Menu {
                ForEach(WavetableFrameTransform.allCases, id: \.self) { transform in
                    Button(transform.title, systemImage: transform.systemImage) {
                        _ = model.transformWavetableFrame(
                            at: index,
                            frameIndex: selectedFrame,
                            transform: transform
                        )
                    }
                }
            } label: {
                Label("Process", systemImage: "slider.horizontal.3")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Apply a non-destructive undoable process to the selected frame.")

            Menu {
                ForEach([1, 2, 4, 8], id: \.self) { count in
                    Button("Insert \(count) transition \(count == 1 ? "frame" : "frames")") {
                        interpolateFrames(count: count)
                    }
                    .disabled(wavetable.frameCount + count > WavetableInstrument.maxFrameCount)
                }
            } label: {
                Label("Morph", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(!canMorphToNext)
            .help("Insert evenly interpolated frames between the selection and the next frame.")

            Spacer(minLength: 0)
        }
        .controlSize(.small)
    }

    private var frameTimeline: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Design.Spacing.sm) {
                    ForEach(frameIDs, id: \.self) { frameID in
                        if let frameIndex = frameIDs.firstIndex(of: frameID) {
                            WavetableFrameTile(
                                frameIndex: frameIndex,
                                samples: WavetableEditor.frame(at: frameIndex, in: wavetable) ?? [],
                                isSelected: frameIndex == selectedFrame,
                                select: { selectFrame(frameIndex) }
                            )
                            .id(frameID)
                            .contextMenu {
                                Button("Copy Frame", systemImage: "doc.on.doc") {
                                    copiedFrame = WavetableEditor.frame(at: frameIndex, in: wavetable)
                                }
                                Button("Paste Frame", systemImage: "doc.on.clipboard") {
                                    guard let copiedFrame else { return }
                                    _ = model.replaceWavetableFrame(
                                        at: index,
                                        frameIndex: frameIndex,
                                        samples: copiedFrame,
                                        status: "Pasted wavetable frame"
                                    )
                                }
                                .disabled(copiedFrame == nil)
                                Divider()
                                Button("Duplicate Frame", systemImage: "plus.square.on.square") {
                                    selectFrame(frameIndex)
                                    duplicateFrame()
                                }
                                .disabled(!canAddFrame)
                                Button("Delete Frame", systemImage: "trash", role: .destructive) {
                                    selectFrame(frameIndex)
                                    deleteFrame()
                                }
                                .disabled(wavetable.frameCount <= 1)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.visible)
            .frame(height: 98)
            .onChange(of: selectedFrame) {
                guard frameIDs.indices.contains(selectedFrame) else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    proxy.scrollTo(frameIDs[selectedFrame], anchor: .center)
                }
            }
        }
        .accessibilityLabel("Wavetable frame timeline")
    }

    @ViewBuilder
    private func controlGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 1) {
            content()
        }
        .padding(2)
        .background(.quaternary.opacity(0.55), in: .rect(cornerRadius: Design.Radius.tile))
    }

    private func iconButton(
        _ label: String,
        systemImage: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.borderless)
        .disabled(!isEnabled)
        .help(label)
        .accessibilityLabel(label)
    }

    private func synchronizeFrameIDs(reset: Bool) {
        if reset {
            frameIDs = (0..<wavetable.frameCount).map { _ in UUID() }
            selectedFrame = 0
            return
        }
        if frameIDs.count < wavetable.frameCount {
            frameIDs.append(contentsOf: (frameIDs.count..<wavetable.frameCount).map { _ in UUID() })
        } else if frameIDs.count > wavetable.frameCount {
            frameIDs.removeLast(frameIDs.count - wavetable.frameCount)
        }
        selectedFrame = min(max(0, selectedFrame), wavetable.frameCount - 1)
    }

    private func selectFrame(_ frameIndex: Int) {
        selectedFrame = min(max(0, frameIndex), wavetable.frameCount - 1)
    }

    private func insertBlankFrame() {
        guard let inserted = model.insertBlankWavetableFrame(at: index, after: selectedFrame) else { return }
        frameIDs.insert(UUID(), at: inserted)
        selectedFrame = inserted
    }

    private func duplicateFrame() {
        guard let inserted = model.duplicateWavetableFrame(at: index, frameIndex: selectedFrame) else { return }
        frameIDs.insert(UUID(), at: inserted)
        selectedFrame = inserted
    }

    private func deleteFrame() {
        let removed = selectedFrame
        guard let nextSelection = model.deleteWavetableFrame(at: index, frameIndex: removed) else { return }
        guard frameIDs.indices.contains(removed) else { return }
        frameIDs.remove(at: removed)
        selectedFrame = nextSelection
    }

    private func moveFrame(to destination: Int) {
        let source = selectedFrame
        guard let moved = model.moveWavetableFrame(at: index, from: source, to: destination) else { return }
        guard frameIDs.indices.contains(source) else { return }
        let frameID = frameIDs.remove(at: source)
        frameIDs.insert(frameID, at: moved)
        selectedFrame = moved
    }

    private func interpolateFrames(count: Int) {
        guard let range = model.interpolateWavetableFrames(at: index, after: selectedFrame, count: count) else { return }
        frameIDs.insert(contentsOf: range.map { _ in UUID() }, at: range.lowerBound)
        selectedFrame = range.lowerBound
    }
}

private enum WavetableDrawTool: String, CaseIterable, Identifiable {
    case pencil
    case line
    case erase

    var id: String { rawValue }

    var title: String {
        switch self {
            case .pencil: "Pencil"
            case .line: "Line"
            case .erase: "Erase"
        }
    }

    var systemImage: String {
        switch self {
            case .pencil: "pencil.tip"
            case .line: "line.diagonal"
            case .erase: "eraser"
        }
    }
}

private enum WavetableAmplitudeGrid: String, CaseIterable, Identifiable {
    case free
    case sixteenth
    case eighth
    case quarter

    var id: String { rawValue }

    var title: String {
        switch self {
            case .free: "Free"
            case .sixteenth: "1/16"
            case .eighth: "1/8"
            case .quarter: "1/4"
        }
    }

    func snapped(_ value: Float) -> Float {
        let step: Float? = switch self {
            case .free: nil
            case .sixteenth: 1 / 16
            case .eighth: 1 / 8
            case .quarter: 1 / 4
        }
        guard let step else { return min(1, max(-1, value)) }
        return min(1, max(-1, (value / step).rounded() * step))
    }
}

private struct WavetableDrawingCanvas: View {
    @Environment(\.colorScheme) private var colorScheme

    let samples: [Float]
    let tool: WavetableDrawTool
    let amplitudeGrid: WavetableAmplitudeGrid
    let beginDrawing: () -> Void
    let updateDrawing: ([Float]) -> Void
    let endDrawing: () -> Void

    @State private var draft: [Float]?
    @State private var strokeOrigin: [Float]?
    @State private var strokeStart: WavetableDrawPoint?
    @State private var previousPoint: WavetableDrawPoint?

    private var displayedSamples: [Float] {
        draft ?? samples
    }

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                drawBackground(context: &context, size: size)
                drawWaveform(context: &context, size: size, samples: displayedSamples)
            }
            .contentShape(.rect)
            .gesture(drawingGesture(size: proxy.size))
        }
        .background(Design.WavetableCanvas.background(colorScheme: colorScheme))
        .clipShape(.rect(cornerRadius: Design.Radius.section))
        .overlay {
            RoundedRectangle(cornerRadius: Design.Radius.section)
                .stroke(Design.WavetableCanvas.grid(colorScheme: colorScheme), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Editable waveform for frame")
        .accessibilityValue("\(samples.count)\u{202F}samples")
        .accessibilityHint("Drag to draw with the selected tool.")
    }

    private func drawingGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !samples.isEmpty else { return }
                let point = drawPoint(at: value.location, size: size)
                if strokeOrigin == nil {
                    strokeOrigin = samples
                    draft = samples
                    strokeStart = point
                    previousPoint = point
                    beginDrawing()
                }
                guard let origin = strokeOrigin,
                      let start = strokeStart,
                      let previous = previousPoint
                else { return }

                let next: [Float]
                switch tool {
                    case .pencil:
                        next = WavetableEditor.drawing(
                            in: draft ?? origin,
                            fromIndex: previous.sampleIndex,
                            fromValue: previous.amplitude,
                            toIndex: point.sampleIndex,
                            toValue: point.amplitude
                        )
                    case .line:
                        next = WavetableEditor.drawing(
                            in: origin,
                            fromIndex: start.sampleIndex,
                            fromValue: start.amplitude,
                            toIndex: point.sampleIndex,
                            toValue: point.amplitude
                        )
                    case .erase:
                        next = WavetableEditor.drawing(
                            in: draft ?? origin,
                            fromIndex: previous.sampleIndex,
                            fromValue: 0,
                            toIndex: point.sampleIndex,
                            toValue: 0
                        )
                }
                draft = next
                previousPoint = point
                updateDrawing(next)
            }
            .onEnded { _ in
                if let draft {
                    updateDrawing(draft)
                }
                endDrawing()
                self.draft = nil
                strokeOrigin = nil
                strokeStart = nil
                previousPoint = nil
            }
    }

    private func drawPoint(at location: CGPoint, size: CGSize) -> WavetableDrawPoint {
        let x = min(max(0, location.x), max(1, size.width))
        let y = min(max(0, location.y), max(1, size.height))
        let sampleIndex = Int(
            (x / max(1, size.width)) * CGFloat(max(0, samples.count - 1))
        ).clamped(to: 0...max(0, samples.count - 1))
        let amplitude = amplitudeGrid.snapped(Float(1 - (2 * y / max(1, size.height))))
        return WavetableDrawPoint(sampleIndex: sampleIndex, amplitude: amplitude)
    }

    private func drawBackground(context: inout GraphicsContext, size: CGSize) {
        let gridColor = Design.WavetableCanvas.grid(colorScheme: colorScheme)
        for division in 1..<8 {
            let x = size.width * CGFloat(division) / 8
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(line, with: .color(gridColor), lineWidth: 1)
        }
        for division in 1..<4 {
            let y = size.height * CGFloat(division) / 4
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(
                line,
                with: .color(division == 2 ? Design.WavetableCanvas.zeroLine(colorScheme: colorScheme) : gridColor),
                lineWidth: division == 2 ? 1.25 : 1
            )
        }
    }

    private func drawWaveform(context: inout GraphicsContext, size: CGSize, samples: [Float]) {
        guard !samples.isEmpty else { return }
        let denominator = CGFloat(max(1, samples.count - 1))
        let points = samples.enumerated().map { index, sample in
            CGPoint(
                x: CGFloat(index) / denominator * size.width,
                y: (1 - CGFloat(min(1, max(-1, sample)))) * 0.5 * size.height
            )
        }

        var fill = Path()
        fill.move(to: CGPoint(x: 0, y: size.height * 0.5))
        for point in points {
            fill.addLine(to: point)
        }
        fill.addLine(to: CGPoint(x: size.width, y: size.height * 0.5))
        fill.closeSubpath()
        context.fill(fill, with: .color(Design.WavetableCanvas.fill(colorScheme: colorScheme)))

        var trace = Path()
        trace.move(to: points[0])
        for point in points.dropFirst() {
            trace.addLine(to: point)
        }
        context.stroke(
            trace,
            with: .color(Design.WavetableCanvas.trace(colorScheme: colorScheme)),
            style: StrokeStyle(lineWidth: 2, lineJoin: .round)
        )

        if samples.count <= 64 {
            let pointColor = Design.WavetableCanvas.samplePoint(colorScheme: colorScheme)
            for point in points {
                context.fill(
                    Path(ellipseIn: CGRect(x: point.x - 2.25, y: point.y - 2.25, width: 4.5, height: 4.5)),
                    with: .color(pointColor)
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: point.x - 2.25, y: point.y - 2.25, width: 4.5, height: 4.5)),
                    with: .color(Design.WavetableCanvas.trace(colorScheme: colorScheme)),
                    lineWidth: 1
                )
            }
        }
    }
}

private struct WavetableDrawPoint {
    var sampleIndex: Int
    var amplitude: Float
}

private struct WavetableFrameTile: View {
    @Environment(\.colorScheme) private var colorScheme

    let frameIndex: Int
    let samples: [Float]
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: Design.Spacing.xs) {
                SampleWaveformView(
                    frames: samples,
                    loop: nil,
                    cornerRadius: Design.Radius.tile,
                    centerLineOpacity: 0.22
                )
                .frame(height: 58)

                Text("FRAME \(frameIndex + 1)")
                    .font(.system(size: 9, weight: isSelected ? .semibold : .regular, design: .monospaced))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .padding(4)
            .frame(width: 86)
            .background(
                isSelected ? Design.Selection.elementBackground(colorScheme: colorScheme) : Color.clear,
                in: .rect(cornerRadius: Design.Radius.section)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Design.Radius.section)
                    .stroke(
                        isSelected
                            ? Design.Selection.elementBorder(colorScheme: colorScheme)
                            : Color.secondary.opacity(0.12),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Frame \(frameIndex + 1)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private extension WavetableFrameShape {
    var title: String {
        switch self {
            case .sine: "Sine"
            case .triangle: "Triangle"
            case .saw: "Saw"
            case .square: "Square"
            case .noise: "Noise"
            case .silence: "Silence"
        }
    }

    var systemImage: String {
        switch self {
            case .sine: "waveform.path"
            case .triangle: "alternatingcurrent"
            case .saw: "chart.line.uptrend.xyaxis"
            case .square: "waveform"
            case .noise: "waveform.badge.magnifyingglass"
            case .silence: "minus"
        }
    }
}

private extension WavetableFrameTransform {
    var title: String {
        switch self {
            case .normalize: "Normalize"
            case .removeDC: "Remove DC Offset"
            case .smooth: "Smooth"
            case .invert: "Invert Polarity"
            case .reverse: "Reverse"
        }
    }

    var systemImage: String {
        switch self {
            case .normalize: "arrow.up.and.down"
            case .removeDC: "scope"
            case .smooth: "wind"
            case .invert: "plusminus"
            case .reverse: "arrow.left.arrow.right"
        }
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(range.upperBound, Swift.max(range.lowerBound, self))
    }
}
