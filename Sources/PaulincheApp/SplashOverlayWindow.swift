import AppKit

@MainActor
private final class DismissibleSplashView: NSView {
    private var isDismissing = false
    var hostFrameObservers: [NSObjectProtocol] = []

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        dismiss()
    }

    func dismiss() {
        guard !isDismissing, let overlay = window else { return }
        isDismissing = true
        for observer in hostFrameObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        hostFrameObservers = []
        let host = overlay.parent

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            overlay.animator().alphaValue = 0
        } completionHandler: { [weak overlay, weak host] in
            Task { @MainActor in
                guard let overlay else { return }
                host?.removeChildWindow(overlay)
                overlay.orderOut(nil)
            }
        }
    }
}

/// Mirrors the hardware splash on screen: a borderless overlay over the app
/// window that dims what's behind it and shows the splash banner centred, for the
/// same warm-up window, then fades out.
enum SplashOverlayWindow {
    static func present(imageData: Data?, duration: TimeInterval) {
        guard let imageData, let image = NSImage(data: imageData) else { return }
        // Defer one turn so the main window exists to cover and dim.
        DispatchQueue.main.async {
            let host = NSApp.windows.first { $0.isVisible && $0.identifier?.rawValue == "main" }
                ?? NSApp.mainWindow
                ?? NSApp.keyWindow
                ?? NSApp.windows.first { $0.isVisible }
            // Clamp to the screen: at cold start the host can still sit at
            // SwiftUI's ideal layout size, far wider than the display.
            let clamped: (NSRect) -> NSRect = { hostFrame in
                guard let screen = NSScreen.main?.visibleFrame else { return hostFrame }
                let intersection = hostFrame.intersection(screen)
                return intersection.isEmpty ? hostFrame : intersection
            }
            let frame = clamped(host?.frame ?? NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800))

            let overlay = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            overlay.isOpaque = false
            overlay.backgroundColor = .clear
            overlay.level = .floating
            overlay.ignoresMouseEvents = false
            overlay.hasShadow = false

            let container = DismissibleSplashView(frame: NSRect(origin: .zero, size: frame.size))
            container.wantsLayer = true
            container.setAccessibilityElement(true)
            container.setAccessibilityRole(.button)
            container.setAccessibilityLabel(NSLocalizedString("Dismiss splash screen", comment: "Splash screen click action"))
            // The dim scrim over the app behind — the standard "focus the modal" look.
            container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor

            let imageView = NSImageView(image: image)
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.translatesAutoresizingMaskIntoConstraints = false
            // The banner's intrinsic size must never win against the window
            // frame: on a borderless auto-layout window its compression
            // resistance otherwise grows the overlay to fit the full-size PNG.
            imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
            imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
            container.addSubview(imageView)
            let aspect = image.size.width > 0 ? image.size.height / image.size.width : 0.283
            NSLayoutConstraint.activate([
                imageView.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                imageView.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                imageView.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.33),
                imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor, multiplier: aspect),
            ])
            overlay.contentView = container

            if let host {
                host.addChildWindow(overlay, ordered: .above)
                // At cold start the host is still at SwiftUI's ideal layout
                // width; the saved frame restores a moment later, and a child
                // window does not follow its parent. Track the host until the
                // splash dismisses so the overlay always covers exactly the
                // window the user sees.
                let syncFrame: (Notification) -> Void = { [weak overlay, weak host] _ in
                    guard let overlay, let host else { return }
                    overlay.setFrame(clamped(host.frame), display: true)
                }
                container.hostFrameObservers = [
                    NotificationCenter.default.addObserver(
                        forName: NSWindow.didResizeNotification, object: host, queue: .main, using: syncFrame
                    ),
                    NotificationCenter.default.addObserver(
                        forName: NSWindow.didMoveNotification, object: host, queue: .main, using: syncFrame
                    ),
                ]
            }
            overlay.orderFront(nil)

            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak container] in
                container?.dismiss()
            }
        }
    }
}
