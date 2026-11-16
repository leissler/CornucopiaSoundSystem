import SwiftUI

/// The single card container every instrument-editor control group shares.
/// Modulation blocks additionally carry a power toggle and an overflow menu
/// with their block actions; context-unavailable blocks (e.g. a one-frame
/// wavetable cannot sweep) explain themselves with a footnote instead of
/// silently greying out.
struct EditorCard<Content: View>: View {
    let title: String
    var accent: Color = .secondary
    var isOn: Binding<Bool>? = nil
    var unavailableReason: String? = nil
    /// Set when this block can never play on real OCS hardware, independent
    /// of `isOn` — unlike `unavailableReason` (which greys the block out
    /// because it doesn't apply right now), this stays fully usable for host
    /// preview/composition and is shown whenever the block is enabled, so the
    /// limitation is visible at the point of use instead of only surfacing
    /// later in Target Lab.
    var ocsIncompatibilityReason: String? = nil
    var onInitialize: (() -> Void)? = nil
    var onRandomize: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            header

            if let unavailableReason {
                Text(unavailableReason)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if showsOCSIncompatibilityReason, let ocsIncompatibilityReason {
                Label(ocsIncompatibilityReason, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }

            content
                .disabled(!controlsActive)
                .opacity(controlsActive ? 1 : 0.35)
        }
        .padding(Design.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: Design.Radius.panel))
    }

    private var showsOCSIncompatibilityReason: Bool {
        isOn?.wrappedValue ?? true
    }

    private var controlsActive: Bool {
        (isOn?.wrappedValue ?? true) && unavailableReason == nil
    }

    private var header: some View {
        HStack(spacing: Design.Spacing.sm) {
            if let isOn {
                Toggle(isOn: isOn) {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                }
                .toggleStyle(PowerToggleStyle())
                .help(isOn.wrappedValue ? "Disable \(title)" : "Enable \(title)")
                .accessibilityLabel("\(title) enabled")
            }

            Text(title)
                .font(Design.Typography.sectionTitle)
                .foregroundStyle(accent)

            Spacer(minLength: 0)

            if onInitialize != nil || onRandomize != nil {
                Menu {
                    if let onInitialize {
                        Button("Initialize", systemImage: "arrow.counterclockwise", action: onInitialize)
                    }
                    if let onRandomize {
                        Button("Randomize", systemImage: "die.face.5", action: onRandomize)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("\(title) actions")
            }
        }
    }
}

private struct PowerToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .foregroundStyle(configuration.isOn ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.borderless)
    }
}
