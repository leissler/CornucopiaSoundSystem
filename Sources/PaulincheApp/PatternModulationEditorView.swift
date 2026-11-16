import Foundation
import Observation
import PaulincheCore
import SwiftUI

extension PatternCompositionScope {
    func editorDescription(sourceRow: Int, channel: Int) -> String {
        switch self {
            case .toNextNote:
                "From row \(String(format: "%02X", sourceRow)) on channel \(channel + 1), until the next note"
            case let .selectedRows(rows):
                "Rectangle rows \(String(format: "%02X", rows.lowerBound))–\(String(format: "%02X", rows.upperBound - 1)), applied to channel \(channel + 1)"
        }
    }
}

enum PatternModulationKind: String, Sendable {
    case vibrato
    case tremolo

    var title: String {
        switch self {
            case .vibrato: "Vibrato"
            case .tremolo: "Tremolo"
        }
    }

    var effectCommand: String {
        switch self {
            case .vibrato: "4"
            case .tremolo: "7"
        }
    }
}

@MainActor
@Observable
final class PatternModulationEditorModel: Identifiable {
    let id = UUID()
    let kind: PatternModulationKind
    let row: Int
    let channel: Int
    let scope: PatternCompositionScope
    var speed: Int
    var depth: Int

    init(
        kind: PatternModulationKind,
        row: Int,
        channel: Int,
        scope: PatternCompositionScope,
        speed: Int = 3,
        depth: Int = 5
    ) {
        self.kind = kind
        self.row = row
        self.channel = channel
        self.scope = scope
        self.speed = speed
        self.depth = depth
    }

    var parameter: UInt8 {
        UInt8((clampedSpeed << 4) | clampedDepth)
    }

    var effectCode: String {
        String(format: "%@%02X", kind.effectCommand, parameter)
    }

    private var clampedSpeed: Int {
        min(15, max(1, speed))
    }

    private var clampedDepth: Int {
        min(15, max(1, depth))
    }
}

struct PatternModulationEditorView: View {
    @Bindable var editor: PatternModulationEditorModel
    let apply: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    Text("Custom \(editor.kind.title)")
                        .font(.headline)
                    Text(editor.scope.editorDescription(sourceRow: editor.row, channel: editor.channel))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: Design.Spacing.md)

                Text(editor.effectCode)
                    .font(Design.Typography.value)
                    .monospacedDigit()
                    .padding(.horizontal, Design.Spacing.sm)
                    .padding(.vertical, Design.Spacing.xs)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: Design.Radius.tile))
                    .accessibilityLabel("Effect code \(editor.effectCode)")
            }

            Divider()

            IntegerParameterRow(
                title: "Speed",
                value: editor.speed,
                range: 1...15,
                unit: "ticks",
                onChange: { editor.speed = $0 }
            )

            IntegerParameterRow(
                title: "Depth",
                value: editor.depth,
                range: 1...15,
                unit: "steps",
                onChange: { editor.depth = $0 }
            )

            HStack(spacing: Design.Spacing.sm) {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Insert", action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Design.Spacing.lg)
        .frame(width: 360)
    }
}
