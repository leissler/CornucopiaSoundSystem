import Foundation
import Observation
import PaulincheCore
import SwiftUI

@MainActor
@Observable
final class PatternDelayEditorModel: Identifiable {
    let id = UUID()
    let row: Int
    let channel: Int
    let scope: PatternCompositionScope
    var timing: PatternDelayTiming
    var repeatCount: Int
    var feedbackPercent: Int

    init(
        row: Int,
        channel: Int,
        scope: PatternCompositionScope,
        timing: PatternDelayTiming = .eighth,
        repeatCount: Int = 3,
        feedbackPercent: Int = 65
    ) {
        self.row = row
        self.channel = channel
        self.scope = scope
        self.timing = timing
        self.repeatCount = repeatCount
        self.feedbackPercent = feedbackPercent
    }

    var settings: PatternDelaySettings {
        PatternDelaySettings(
            timing: timing,
            repeatCount: repeatCount,
            feedbackPercent: feedbackPercent
        )
    }

    var sourceDescription: String {
        switch scope {
            case .toNextNote:
                "Note at row \(String(format: "%02X", row)), channel \(channel + 1)"
            case let .selectedRows(rows):
                "All notes in the selected rectangle, rows \(String(format: "%02X", rows.lowerBound))–\(String(format: "%02X", rows.upperBound - 1))"
        }
    }

    var offsetSummary: String {
        (1...settings.repeatCount)
            .map { "+\(settings.timing.rowOffset(forRepeat: $0))" }
            .joined(separator: " · ")
    }
}

struct PatternDelayEditorView: View {
    @Bindable var editor: PatternDelayEditorModel
    let apply: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text("Insert Delay")
                    .font(.headline)
                Text(editor.sourceDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            ParameterControlRow(title: "Rhythm") {
                Picker("Rhythm", selection: $editor.timing) {
                    ForEach(PatternDelayTiming.allCases, id: \.self) { timing in
                        Text(timing.displayName).tag(timing)
                    }
                }
                .labelsHidden()
            }

            IntegerParameterRow(
                title: "Repeats",
                value: editor.repeatCount,
                range: 1...16,
                unit: "echoes",
                onChange: { editor.repeatCount = $0 }
            )

            IntegerParameterRow(
                title: "Feedback",
                value: editor.feedbackPercent,
                range: 1...99,
                unit: "%",
                onChange: { editor.feedbackPercent = $0 }
            )

            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text("Target row offsets")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(editor.offsetSummary)
                    .font(Design.Typography.valueCompact)
                    .monospacedDigit()
                    .lineLimit(2)
            }

            Text("Repeats stay on their source channel. Occupied cells and repeats beyond the current pattern are skipped.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: Design.Spacing.sm) {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Insert", action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Design.Spacing.lg)
        .frame(width: 440)
    }
}

private extension PatternDelayTiming {
    var displayName: String {
        switch self {
            case .sixteenth: "1/16"
            case .dottedSixteenth: "1/16 dotted"
            case .eighthTriplet: "1/8 triplet"
            case .eighth: "1/8"
            case .dottedEighth: "1/8 dotted"
            case .quarterTriplet: "1/4 triplet"
            case .quarter: "1/4"
        }
    }
}
