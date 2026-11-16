import PaulincheControl
import SwiftUI

/// Reusable momentary MIDI-capture affordance. The same badge can also mark an
/// audio element that currently owns MIDI focus without enabling capture.
struct MIDIInputBadge: View {
    var hasMIDIFocus: Bool = false
    var isCapturing: Bool = false

    var body: some View {
        Image(systemName: "pianokeys")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(isCapturing ? Color.accentColor : .primary)
            .overlay(alignment: .topTrailing) {
                if hasMIDIFocus || isCapturing {
                    Circle()
                        .fill(isCapturing ? Color.accentColor : Color.green)
                        .frame(width: 6, height: 6)
                        .offset(x: 4, y: -3)
                }
            }
    }
}

struct MIDIInputCaptureButton: View {
    @Bindable var model: PaulincheAppModel
    var title: String
    var prompt: String
    var maximumAcceptedEventCount: Int = 1
    var surfaceSceneID: ControlSurfaceSceneID = .instrumentEditor
    var accessibilityLabel: String
    var help: String
    var capture: (ControlSurfaceEvent) -> String?

    @State private var captureID: UUID?

    var body: some View {
        Button(action: {}) {
            MIDIInputBadge(isCapturing: isCapturing)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .accessibilityLabel(accessibilityLabel)
        .help(help)
        .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, perform: {}) { isPressing in
            if isPressing {
                beginCapture()
            } else {
                endCapture()
            }
        }
        .onDisappear(perform: endCapture)
        .animation(.easeOut(duration: 0.12), value: isCapturing)
    }

    private var isCapturing: Bool {
        guard let captureID else { return false }
        return model.midiInputCapture?.id == captureID
    }

    private func beginCapture() {
        guard captureID == nil else { return }
        captureID = model.beginMIDIInputCapture(
            title: title,
            prompt: prompt,
            maximumAcceptedEventCount: maximumAcceptedEventCount,
            surfaceSceneID: surfaceSceneID,
            handler: capture
        )
    }

    private func endCapture() {
        guard let captureID else { return }
        model.endMIDIInputCapture(id: captureID)
        self.captureID = nil
    }
}

/// Window-root host for the momentary MIDI capture prompt. Keeping presentation
/// outside the button prevents clipping in compact cards while capture semantics
/// remain reusable at any call site.
private struct MIDIInputCaptureOverlayModifier: ViewModifier {
    @Bindable var model: PaulincheAppModel

    func body(content: Content) -> some View {
        content.overlay {
            if let state = model.midiInputCapture {
                captureOverlay(state)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.12), value: model.midiInputCapture != nil)
    }

    private func captureOverlay(_ state: MIDIInputCaptureState) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.xs) {
            Label(state.title, systemImage: "pianokeys")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(state.captureFeedback.map { "Captured: \($0)" } ?? state.prompt)
                .font(.caption)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, Design.Spacing.md)
        .padding(.vertical, Design.Spacing.sm)
        .frame(width: 250, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Design.Radius.panel))
        .overlay {
            RoundedRectangle(cornerRadius: Design.Radius.panel)
                .stroke(Color.accentColor.opacity(0.55), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

extension View {
    func midiInputCaptureOverlay(model: PaulincheAppModel) -> some View {
        modifier(MIDIInputCaptureOverlayModifier(model: model))
    }
}
