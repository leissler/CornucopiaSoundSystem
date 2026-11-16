import SwiftUI

struct FocusedPaneOverlay: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            .stroke(Color.accentColor.opacity(0.55), lineWidth: 1.5)
            .padding(1)
            .allowsHitTesting(false)
    }
}

extension View {
    /// Frames a focusable pane with the standard keyboard-focus ring, insetting
    /// the content by `Design.Spacing.focusInset` so the ring has breathing room
    /// instead of sitting on the content edge.
    func focusPaneRing(_ isFocused: Bool, alignment: Alignment = .center) -> some View {
        padding(Design.Spacing.focusInset)
            .overlay(alignment: alignment) {
                if isFocused {
                    FocusedPaneOverlay()
                }
            }
    }
}
