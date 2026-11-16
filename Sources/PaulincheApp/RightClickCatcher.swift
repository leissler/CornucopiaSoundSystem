import AppKit
import SwiftUI

/// A transparent overlay that reports secondary (right / control) clicks while
/// letting every other event fall through to the SwiftUI views beneath it.
///
/// `hitTest` deliberately returns `nil` for non-secondary events, so a primary
/// drag on a waveform beacon still reaches its `DragGesture` underneath — the
/// right-click value editor and the drag never compete for the same gesture.
struct RightClickCatcher: NSViewRepresentable {
    var onSecondaryClick: () -> Void

    func makeNSView(context: Context) -> NSView {
        CatchView(onSecondaryClick: onSecondaryClick)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? CatchView)?.onSecondaryClick = onSecondaryClick
    }

    private final class CatchView: NSView {
        var onSecondaryClick: () -> Void

        init(onSecondaryClick: @escaping () -> Void) {
            self.onSecondaryClick = onSecondaryClick
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func hitTest(_ point: NSPoint) -> NSView? {
            switch NSApp.currentEvent?.type {
                case .rightMouseDown, .rightMouseUp, .rightMouseDragged:
                    super.hitTest(point)
                default:
                    nil
            }
        }

        override func rightMouseDown(with event: NSEvent) {
            onSecondaryClick()
        }
    }
}
