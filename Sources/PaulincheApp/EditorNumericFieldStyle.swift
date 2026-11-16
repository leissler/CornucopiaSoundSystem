import SwiftUI

/// Stable geometry and typography for compact numeric inputs in editor cards.
/// Centering is intentional: units and range prefixes already live outside the
/// field, so trailing alignment only makes short values look off-balance.
extension View {
    func editorNumericFieldStyle(controlSize: ControlSize = .small) -> some View {
        modifier(EditorNumericFieldModifier(controlSize: controlSize))
    }
}

private struct EditorNumericFieldModifier: ViewModifier {
    var controlSize: ControlSize

    func body(content: Content) -> some View {
        content
            .font(Design.Typography.valueCompact)
            .multilineTextAlignment(.center)
            .textFieldStyle(.roundedBorder)
            .controlSize(controlSize)
            .frame(width: 52)
    }
}
