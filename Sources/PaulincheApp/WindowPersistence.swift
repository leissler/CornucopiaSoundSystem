import AppKit
import SwiftUI

let visibleApplicationName = "Cornucopia"
let visibleApplicationFullName = "Cornucopia Sound System II"
let visibleApplicationShortName = "Cornucopia"
let visibleProjectTypeName = "Cornucopia Project"

extension View {
    func paulincheWindowPersistence(
        identifier: String,
        title: String = visibleApplicationName,
        isDocumentEdited: Bool = false,
        onWindowShouldClose: (() -> Bool)? = nil
    ) -> some View {
        overlay(alignment: .topLeading) {
            WindowPersistenceView(identifier: identifier, title: title, isDocumentEdited: isDocumentEdited, onWindowShouldClose: onWindowShouldClose)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
    }
}

struct WindowPersistenceView: NSViewRepresentable {
    var identifier: String
    var title: String
    var isDocumentEdited: Bool
    var onWindowShouldClose: (() -> Bool)?

    func makeCoordinator() -> Coordinator {
        Coordinator(identifier: identifier)
    }

    func makeNSView(context: Context) -> NSView {
        let view = WindowPersistenceNSView(frame: .zero)
        view.onWindowAvailable = { [coordinator = context.coordinator, title, isDocumentEdited, onWindowShouldClose] window in
            coordinator.attach(to: window, title: title, isDocumentEdited: isDocumentEdited, onWindowShouldClose: onWindowShouldClose)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let view = nsView as? WindowPersistenceNSView {
            view.onWindowAvailable = { [coordinator = context.coordinator, title, isDocumentEdited, onWindowShouldClose] window in
                coordinator.attach(to: window, title: title, isDocumentEdited: isDocumentEdited, onWindowShouldClose: onWindowShouldClose)
            }
        }
        context.coordinator.attach(to: nsView.window, title: title, isDocumentEdited: isDocumentEdited, onWindowShouldClose: onWindowShouldClose)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        private let identifier: String
        private weak var window: NSWindow?
        private var didRestore = false
        private var onWindowShouldClose: (() -> Bool)?

        init(identifier: String) {
            self.identifier = identifier
        }

        func attach(to window: NSWindow?, title: String, isDocumentEdited: Bool, onWindowShouldClose: (() -> Bool)?) {
            guard let window else { return }
            self.onWindowShouldClose = onWindowShouldClose
            apply(title: title, isDocumentEdited: isDocumentEdited, to: window)
            DispatchQueue.main.async { [weak self, weak window] in
                self?.apply(title: title, isDocumentEdited: isDocumentEdited, to: window)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self, weak window] in
                self?.apply(title: title, isDocumentEdited: isDocumentEdited, to: window)
            }

            guard self.window !== window else { return }
            detach()
            self.window = window
            window.delegate = self
            restore(window)
            registerNotifications(for: window)
        }

        func detach() {
            NotificationCenter.default.removeObserver(self)
            if window?.delegate === self {
                window?.delegate = nil
            }
            window = nil
            didRestore = false
        }

        // NSWindowDelegate: gates the native close box (and Cmd-W's default window
        // handling) behind the same unsaved-changes decision `closeProject()` already
        // makes, so the "document" the window shows is actually resolved before the
        // window disappears, not just whenever a new/open action next checks it.
        func windowShouldClose(_ sender: NSWindow) -> Bool {
            onWindowShouldClose?() ?? true
        }

        @objc private func windowFrameDidChange(_ notification: Notification) {
            guard let window = notification.object as? NSWindow else { return }
            save(window)
        }

        private func apply(title: String, isDocumentEdited: Bool, to window: NSWindow?) {
            guard let window else { return }
            window.identifier = NSUserInterfaceItemIdentifier(identifier)
            window.title = title
            window.isDocumentEdited = isDocumentEdited
            window.representedURL = nil
        }

        private func registerNotifications(for window: NSWindow) {
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(windowFrameDidChange(_:)), name: NSWindow.didMoveNotification, object: window)
            center.addObserver(self, selector: #selector(windowFrameDidChange(_:)), name: NSWindow.didResizeNotification, object: window)
            center.addObserver(self, selector: #selector(windowFrameDidChange(_:)), name: NSWindow.didChangeScreenNotification, object: window)
            center.addObserver(self, selector: #selector(windowFrameDidChange(_:)), name: NSWindow.didEndLiveResizeNotification, object: window)
        }

        private func restore(_ window: NSWindow) {
            guard !didRestore else { return }
            didRestore = true

            guard let snapshot = WindowFrameSnapshot.load(identifier: identifier) else {
                save(window)
                return
            }

            let screen = NSScreen.screen(at: snapshot.screenIndex) ?? window.screen ?? NSScreen.main
            guard let screen else { return }
            window.setFrame(snapshot.frame(on: screen), display: true)
        }

        private func save(_ window: NSWindow) {
            guard let snapshot = WindowFrameSnapshot(window: window) else { return }
            snapshot.save(identifier: identifier)
        }
    }
}

private final class WindowPersistenceNSView: NSView {
    var onWindowAvailable: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowAvailable?(window)
    }
}

private struct WindowFrameSnapshot: Codable {
    var screenIndex: Int
    var relativeX: Double
    var relativeY: Double
    var width: Double
    var height: Double

    @MainActor
    init?(window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return nil }
        let visibleFrame = screen.visibleFrame
        let frame = window.frame
        screenIndex = NSScreen.index(of: screen) ?? 0
        relativeX = frame.minX - visibleFrame.minX
        relativeY = frame.minY - visibleFrame.minY
        width = frame.width
        height = frame.height
    }

    func frame(on screen: NSScreen) -> NSRect {
        let visibleFrame = screen.visibleFrame
        let restoredWidth = min(max(width, 980), visibleFrame.width)
        let restoredHeight = min(max(height, 620), visibleFrame.height)
        let minX = visibleFrame.minX
        let maxX = visibleFrame.maxX - restoredWidth
        let minY = visibleFrame.minY
        let maxY = visibleFrame.maxY - restoredHeight
        let x = min(max(minX + relativeX, minX), maxX)
        let y = min(max(minY + relativeY, minY), maxY)
        return NSRect(x: x, y: y, width: restoredWidth, height: restoredHeight)
    }

    func save(identifier: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: key(identifier: identifier))
    }

    static func load(identifier: String) -> WindowFrameSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key(identifier: identifier)) else { return nil }
        return try? JSONDecoder().decode(WindowFrameSnapshot.self, from: data)
    }

    private func key(identifier: String) -> String {
        Self.key(identifier: identifier)
    }

    private static func key(identifier: String) -> String {
        "Paulinche.WindowFrame.\(identifier)"
    }
}

private extension NSScreen {
    static func index(of screen: NSScreen) -> Int? {
        screens.firstIndex { $0 === screen }
    }

    static func screen(at index: Int) -> NSScreen? {
        guard screens.indices.contains(index) else { return nil }
        return screens[index]
    }
}
