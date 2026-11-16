import SwiftUI

/// A naked, uppercase group heading above a run of `EditorCard`s — the second
/// hierarchy level that separates signal-flow stages (Source, Timbre, …)
/// without adding another box.
struct EditorGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .kerning(0.8)
                .textCase(.uppercase)
                .foregroundStyle(.tertiary)

            content
        }
    }
}
