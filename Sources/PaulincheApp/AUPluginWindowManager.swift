import AppKit
import PaulincheEngine
import SwiftUI

/// One resizable window per open AU plugin UI — the DAW paradigm, replacing
/// the previous sheet-on-sheet hosting. Deliberately plain `NSWindow` instead
/// of `WindowGroup(id:for:)`: plugin windows are bound to *transient*
/// `AudioUnitInstance`s (they die with their assistant/bake sheet), so scene
/// state-restoration would resurrect windows whose instance is gone, and
/// teardown must be a deterministic, synchronous `closeAll()` from the
/// owner's existing lifecycle hooks.
///
/// Each owning context (bake sheet, import assistant) holds its own manager,
/// so "sheet closed ⇒ its plugin windows close" stays a one-liner.
@MainActor
final class AUPluginWindowManager: NSObject, NSWindowDelegate {
    private final class Entry {
        let window: NSWindow
        /// Retained for KVO on `preferredContentSize` (the AUv3 resize path).
        let viewController: NSViewController?
        var preferredSizeObservation: NSKeyValueObservation?

        init(window: NSWindow, viewController: NSViewController?) {
            self.window = window
            self.viewController = viewController
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    private var cascadePoint: NSPoint = .zero

    /// Opens (or focuses) the plugin window for `instance`. The custom view
    /// controller is resolved here, before the window exists, so the window
    /// can open at the AU's wish size instead of a guess.
    func open(_ instance: AudioUnitInstance, title: String) {
        if let entry = entries[ObjectIdentifier(instance)] {
            entry.window.makeKeyAndOrderFront(nil)
            return
        }
        Task { @MainActor [weak self] in
            let viewController = await instance.requestViewController()
            guard let self else { return }
            if let entry = self.entries[ObjectIdentifier(instance)] {
                entry.window.makeKeyAndOrderFront(nil)
                return
            }
            self.present(instance: instance, viewController: viewController, title: title)
        }
    }

    func close(_ instance: AudioUnitInstance) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(instance)) else { return }
        tearDown(entry)
    }

    func closeAll() {
        let open = entries.values
        entries.removeAll()
        for entry in open {
            tearDown(entry)
        }
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let key = entries.first(where: { $0.value.window === window })?.key
        else { return }
        entries[key]?.preferredSizeObservation?.invalidate()
        entries.removeValue(forKey: key)
    }

    // MARK: Window building

    private func present(instance: AudioUnitInstance, viewController: NSViewController?, title: String) {
        let screenVisible = NSScreen.main?.visibleFrame.size ?? .zero
        let pluginSize: CGSize = if let viewController {
            AUPluginWindowSizing.initialContentSize(
                preferred: viewController.preferredContentSize,
                fitting: viewController.view.fittingSize,
                frame: viewController.view.frame.size,
                screenVisible: screenVisible
            )
        } else {
            AUPluginWindowSizing.fallback
        }
        let contentSize = pluginSize

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentMinSize = AUPluginWindowSizing.minimum

        let hostingView = NSHostingView(
            rootView: AudioUnitParameterHostView(instance: instance, resolvedCustomViewController: viewController)
        )
        hostingView.frame = NSRect(origin: .zero, size: contentSize)
        hostingView.autoresizingMask = [.width, .height]
        window.contentView = hostingView
        window.delegate = self
        window.center()
        cascadePoint = window.cascadeTopLeft(from: cascadePoint)

        let entry = Entry(window: window, viewController: viewController)
        // AUv3 views (often out-of-process) report their real size only after
        // the remote UI attaches — follow `preferredContentSize` for as long
        // as the window lives. KVO fires on an arbitrary thread; hop home.
        entry.preferredSizeObservation = viewController?.observe(
            \.preferredContentSize,
            options: [.new]
        ) { [weak self] observedController, _ in
            let size = observedController.preferredContentSize
            Task { @MainActor [weak self] in
                self?.applyPluginRequestedSize(size, toWindowOf: instance)
            }
        }
        entries[ObjectIdentifier(instance)] = entry

        window.makeKeyAndOrderFront(nil)
    }

    private func tearDown(_ entry: Entry) {
        entry.preferredSizeObservation?.invalidate()
        entry.window.delegate = nil
        entry.window.close()
    }

    private func applyPluginRequestedSize(_ pluginSize: CGSize, toWindowOf instance: AudioUnitInstance) {
        guard AUPluginWindowSizing.isPlausible(pluginSize),
              let entry = entries[ObjectIdentifier(instance)]
        else { return }
        let window = entry.window
        // A user drag mid-flight wins over the plugin; reacting here would
        // fight the resize loop the plugin itself may have triggered.
        guard !window.inLiveResize else { return }

        let target = pluginSize
        let current = window.contentRect(forFrameRect: window.frame).size
        guard abs(current.width - target.width) > 1 || abs(current.height - target.height) > 1 else { return }

        // Resize around the top-left corner so the title bar stays put.
        var newFrame = window.frameRect(forContentRect: NSRect(origin: .zero, size: target))
        newFrame.origin.x = window.frame.origin.x
        newFrame.origin.y = window.frame.maxY - newFrame.height
        window.setFrame(newFrame, display: true, animate: false)
    }
}
