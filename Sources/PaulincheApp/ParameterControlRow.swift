import SwiftUI

/// A stacked label above an arbitrary control (picker, button row) sharing
/// `ParameterRow`'s label typography, so mixed card contents stay aligned.
struct ParameterControlRow<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            control
        }
    }
}
