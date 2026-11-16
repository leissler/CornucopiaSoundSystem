import Foundation
import Observation
import PaulincheCore
import SwiftUI

@MainActor
@Observable
final class PatternGateStepModel: Identifiable {
    let id = UUID()
    let number: Int
    var isOpen: Bool

    init(number: Int, isOpen: Bool) {
        self.number = number
        self.isOpen = isOpen
    }
}

@MainActor
@Observable
final class PatternGateEditorModel: Identifiable {
    let id = UUID()
    let row: Int
    let channel: Int
    let scope: PatternCompositionScope
    var openVolume: Int
    var rate: PatternGateRate
    var steps: [PatternGateStepModel]

    init(
        row: Int,
        channel: Int,
        scope: PatternCompositionScope,
        openVolume: Int = 64,
        rate: PatternGateRate = .row,
        pattern: [Bool] = [true, false, true, false, false, true, false, false]
    ) {
        self.row = row
        self.channel = channel
        self.scope = scope
        self.openVolume = openVolume
        self.rate = rate
        self.steps = pattern.enumerated().map {
            PatternGateStepModel(number: $0.offset + 1, isOpen: $0.element)
        }
    }

    var gatePattern: PatternGatePattern {
        PatternGatePattern(
            steps: steps.map(\.isOpen),
            openVolume: UInt8(min(64, max(1, openVolume))),
            rate: rate
        )
    }

    var volumeSummary: String {
        String(format: "VOL %02d / 00", gatePattern.openVolume)
    }

    var previewRequest: PatternGatePreviewRequest {
        PatternGatePreviewRequest(
            row: row,
            channel: channel,
            scope: scope,
            pattern: gatePattern
        )
    }

    func setStepCount(_ count: Int) {
        let target = [4, 8, 16].contains(count) ? count : 8
        if target < steps.count {
            steps.removeLast(steps.count - target)
            return
        }
        guard target > steps.count else { return }
        let states = steps.map(\.isOpen)
        for index in steps.count..<target {
            steps.append(PatternGateStepModel(
                number: index + 1,
                isOpen: states[index % states.count]
            ))
        }
    }

    func invert() {
        for step in steps {
            step.isOpen.toggle()
        }
    }

    func clear() {
        for step in steps {
            step.isOpen = false
        }
    }
}

struct PatternGateEditorView: View {
    @Bindable var editor: PatternGateEditorModel
    let isPreviewing: Bool
    let preview: () -> Void
    let stopPreview: () -> Void
    let apply: () -> Void
    let cancel: () -> Void

    private let columns = Array(
        repeating: GridItem(.flexible(minimum: 36, maximum: 48), spacing: Design.Spacing.xs),
        count: 8
    )

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    Text("Custom Rhythmic Gate")
                        .font(.headline)
                    Text(editor.scope.editorDescription(sourceRow: editor.row, channel: editor.channel))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: Design.Spacing.md)

                Text(editor.volumeSummary)
                    .font(Design.Typography.value)
                    .monospacedDigit()
                    .padding(.horizontal, Design.Spacing.sm)
                    .padding(.vertical, Design.Spacing.xs)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: Design.Radius.tile))
                    .accessibilityLabel("Gate levels \(editor.volumeSummary)")
            }

            Divider()

            ParameterControlRow(title: "Pattern Length") {
                Picker("Pattern Length", selection: Binding(
                    get: { editor.steps.count },
                    set: { editor.setStepCount($0) }
                )) {
                    Text("4 Steps").tag(4)
                    Text("8 Steps").tag(8)
                    Text("16 Steps").tag(16)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            ParameterControlRow(title: "Gate Rate") {
                Picker("Gate Rate", selection: $editor.rate) {
                    Text("1×").tag(PatternGateRate.row)
                    Text("2×").tag(PatternGateRate.double)
                    Text("3×").tag(PatternGateRate.triple)
                    Text("4×").tag(PatternGateRate.quadruple)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: Design.Spacing.xs) {
                ForEach(editor.steps) { step in
                    GateStepButton(step: step)
                }
            }

            HStack(spacing: Design.Spacing.sm) {
                Button("Invert", action: editor.invert)
                Button("Clear", action: editor.clear)
                Spacer()
            }
            .controlSize(.small)

            IntegerParameterRow(
                title: "Open Level",
                value: editor.openVolume,
                range: 1...64,
                unit: "volume",
                onChange: { editor.openVolume = $0 }
            )

            HStack(spacing: Design.Spacing.sm) {
                Button(action: isPreviewing ? stopPreview : preview) {
                    Label(
                        isPreviewing ? "Stop Preview" : "Preview",
                        systemImage: isPreviewing ? "stop.fill" : "play.fill"
                    )
                }
                .help("Preview this gate without changing the pattern")

                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Insert", action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Design.Spacing.lg)
        .frame(width: 440)
        .onChange(of: editor.gatePattern) { _, _ in
            if isPreviewing {
                preview()
            }
        }
        .onDisappear(perform: stopPreview)
    }
}

private struct GateStepButton: View {
    @Bindable var step: PatternGateStepModel

    var body: some View {
        Button {
            step.isOpen.toggle()
        } label: {
            VStack(spacing: Design.Spacing.xs) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: Design.Radius.tile)
                    .fill(step.isOpen ? Color.accentColor : Color.secondary.opacity(0.35))
                    .frame(height: step.isOpen ? 30 : 6)
                Text(String(format: "%02d", step.number))
                    .font(Design.Typography.valueCompact)
                    .foregroundStyle(.secondary)
            }
            .padding(Design.Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(
                step.isOpen ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06),
                in: RoundedRectangle(cornerRadius: Design.Radius.tile)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Design.Radius.tile)
                    .stroke(.separator, lineWidth: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Gate step \(step.number)")
        .accessibilityValue(step.isOpen ? "Open" : "Closed")
        .accessibilityHint("Toggles this rhythm step")
    }
}
