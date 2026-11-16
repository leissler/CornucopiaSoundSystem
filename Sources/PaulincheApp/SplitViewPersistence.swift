import AppKit
import SwiftUI

enum PaulincheLayoutDefaults {
    static let sidebarMinWidth: CGFloat = 250
    static let sidebarWidth: CGFloat = 290
    static let sidebarLibraryPaneMinHeight: CGFloat = 180
    static let sidebarLibraryPaneHeight: CGFloat = 240
    static let sidebarOrdersPaneHeight: CGFloat = 240
    static let sidebarOrdersPaneMinHeight: CGFloat = 130
    static let sidebarInstrumentsPaneMinHeight: CGFloat = 160
    static let patternMinWidth: CGFloat = 580
    static let inspectorMinWidth: CGFloat = 280
    static let inspectorWidth: CGFloat = 320
}

extension View {
    func paulincheSplitPersistence(identifier: String) -> some View {
        background {
            SplitViewPersistenceView(identifier: identifier)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
    }

    func paulincheVerticalSplitPersistence(identifier: String) -> some View {
        background {
            VerticalSplitViewPersistenceView(identifier: identifier)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
    }
}

private struct SplitViewPersistenceView: NSViewRepresentable {
    var identifier: String

    func makeCoordinator() -> Coordinator {
        Coordinator(identifier: identifier)
    }

    func makeNSView(context: Context) -> NSView {
        let view = SplitPersistenceNSView(frame: .zero)
        view.onSuperviewChanged = { [coordinator = context.coordinator, weak view] in
            coordinator.attach(from: view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.attach(from: nsView)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject {
        private let identifier: String
        private weak var splitView: NSSplitView?
        private var resizeObserver: NSObjectProtocol?
        private var didRestore = false
        private var isRestoring = false
        private var restoreAttempts = 0

        init(identifier: String) {
            self.identifier = identifier
        }

        func attach(from view: NSView?) {
            guard let splitView = view?.firstSuperview(of: NSSplitView.self) else { return }
            guard self.splitView !== splitView else {
                restoreWhenReady(splitView)
                return
            }

            detach()
            self.splitView = splitView
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSSplitView.didResizeSubviewsNotification,
                object: splitView,
                queue: .main
            ) { [weak self, weak splitView] _ in
                guard let self, let splitView else { return }
                Task { @MainActor in
                    self.save(splitView)
                }
            }
            restoreWhenReady(splitView)
        }

        func detach() {
            if let resizeObserver {
                NotificationCenter.default.removeObserver(resizeObserver)
            }
            resizeObserver = nil
            splitView = nil
            didRestore = false
            isRestoring = false
            restoreAttempts = 0
        }

        private func restoreWhenReady(_ splitView: NSSplitView) {
            guard !didRestore else { return }
            guard splitView.subviews.count >= 3, splitView.bounds.width > 0 else {
                scheduleRestoreRetry(splitView)
                return
            }

            didRestore = true
            guard let snapshot = SplitWidthSnapshot.load(identifier: identifier) else { return }
            apply(snapshot, to: splitView)
        }

        private func scheduleRestoreRetry(_ splitView: NSSplitView) {
            guard restoreAttempts < 20 else {
                didRestore = true
                return
            }
            restoreAttempts += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self, weak splitView] in
                guard let self, let splitView else { return }
                self.restoreWhenReady(splitView)
            }
        }

        private func apply(_ snapshot: SplitWidthSnapshot, to splitView: NSSplitView) {
            let dividerThickness = splitView.dividerThickness
            let totalWidth = splitView.bounds.width
            let maximumSideWidth = max(
                PaulincheLayoutDefaults.sidebarMinWidth,
                totalWidth - PaulincheLayoutDefaults.patternMinWidth - PaulincheLayoutDefaults.inspectorMinWidth - (dividerThickness * 2)
            )
            let leftWidth = min(max(snapshot.sidebarWidth, PaulincheLayoutDefaults.sidebarMinWidth), maximumSideWidth)
            let rightWidth = min(max(snapshot.inspectorWidth, PaulincheLayoutDefaults.inspectorMinWidth), maximumSideWidth)
            let secondDividerPosition = max(
                leftWidth + PaulincheLayoutDefaults.patternMinWidth + dividerThickness,
                totalWidth - rightWidth - dividerThickness
            )

            isRestoring = true
            splitView.setPosition(leftWidth, ofDividerAt: 0)
            splitView.setPosition(secondDividerPosition, ofDividerAt: 1)
            DispatchQueue.main.async { [weak self] in
                self?.isRestoring = false
            }
        }

        private func save(_ splitView: NSSplitView) {
            guard !isRestoring, splitView.subviews.count >= 3 else { return }
            let sidebarWidth = splitView.subviews[0].frame.width
            let inspectorWidth = splitView.subviews[2].frame.width
            guard sidebarWidth > 0, inspectorWidth > 0 else { return }
            SplitWidthSnapshot(sidebarWidth: sidebarWidth, inspectorWidth: inspectorWidth)
                .save(identifier: identifier)
        }
    }
}

private final class SplitPersistenceNSView: NSView {
    var onSuperviewChanged: (() -> Void)?

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        onSuperviewChanged?()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onSuperviewChanged?()
    }
}

private struct SplitWidthSnapshot: Codable {
    var sidebarWidth: CGFloat
    var inspectorWidth: CGFloat

    func save(identifier: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: key(identifier: identifier))
    }

    static func load(identifier: String) -> SplitWidthSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key(identifier: identifier)) else { return nil }
        return try? JSONDecoder().decode(SplitWidthSnapshot.self, from: data)
    }

    private func key(identifier: String) -> String {
        Self.key(identifier: identifier)
    }

    private static func key(identifier: String) -> String {
        "Paulinche.SplitView.\(identifier)"
    }
}

private struct VerticalSplitViewPersistenceView: NSViewRepresentable {
    var identifier: String

    func makeCoordinator() -> Coordinator {
        Coordinator(identifier: identifier)
    }

    func makeNSView(context: Context) -> NSView {
        let view = SplitPersistenceNSView(frame: .zero)
        view.onSuperviewChanged = { [coordinator = context.coordinator, weak view] in
            coordinator.attach(from: view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.attach(from: nsView)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject {
        private let identifier: String
        private weak var splitView: NSSplitView?
        private var resizeObserver: NSObjectProtocol?
        private var didRestore = false
        private var isRestoring = false
        private var restoreAttempts = 0

        init(identifier: String) {
            self.identifier = identifier
        }

        func attach(from view: NSView?) {
            guard let splitView = view?.firstSuperview(of: NSSplitView.self), !splitView.isVertical else { return }
            guard self.splitView !== splitView else {
                restoreWhenReady(splitView)
                return
            }

            detach()
            self.splitView = splitView
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSSplitView.didResizeSubviewsNotification,
                object: splitView,
                queue: .main
            ) { [weak self, weak splitView] _ in
                guard let self, let splitView else { return }
                Task { @MainActor in
                    self.save(splitView)
                }
            }
            restoreWhenReady(splitView)
        }

        func detach() {
            if let resizeObserver {
                NotificationCenter.default.removeObserver(resizeObserver)
            }
            resizeObserver = nil
            splitView = nil
            didRestore = false
            isRestoring = false
            restoreAttempts = 0
        }

        private func restoreWhenReady(_ splitView: NSSplitView) {
            guard !didRestore else { return }
            guard splitView.subviews.count >= 2, splitView.bounds.height > 0 else {
                scheduleRestoreRetry(splitView)
                return
            }

            didRestore = true
            let snapshot = VerticalSplitHeightSnapshot.load(identifier: identifier)
            apply(topPaneHeight: snapshot?.topPaneHeight ?? PaulincheLayoutDefaults.sidebarOrdersPaneHeight, to: splitView)
        }

        private func scheduleRestoreRetry(_ splitView: NSSplitView) {
            guard restoreAttempts < 20 else {
                didRestore = true
                return
            }
            restoreAttempts += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self, weak splitView] in
                guard let self, let splitView else { return }
                self.restoreWhenReady(splitView)
            }
        }

        private func apply(topPaneHeight: CGFloat, to splitView: NSSplitView) {
            isRestoring = true
            splitView.setPosition(clampedTopPaneHeight(topPaneHeight, in: splitView), ofDividerAt: 0)
            DispatchQueue.main.async { [weak self] in
                self?.isRestoring = false
            }
        }

        private func save(_ splitView: NSSplitView) {
            guard !isRestoring, splitView.subviews.count >= 2 else { return }
            let topPaneHeight = splitView.subviews[0].frame.height
            guard topPaneHeight > 0 else { return }
            VerticalSplitHeightSnapshot(topPaneHeight: clampedTopPaneHeight(topPaneHeight, in: splitView))
                .save(identifier: identifier)
        }

        private func clampedTopPaneHeight(_ height: CGFloat, in splitView: NSSplitView) -> CGFloat {
            let maximumHeight = max(
                PaulincheLayoutDefaults.sidebarOrdersPaneMinHeight,
                splitView.bounds.height - PaulincheLayoutDefaults.sidebarInstrumentsPaneMinHeight - splitView.dividerThickness
            )
            return min(
                max(height, PaulincheLayoutDefaults.sidebarOrdersPaneMinHeight),
                maximumHeight
            )
        }
    }
}

private struct VerticalSplitHeightSnapshot: Codable {
    var topPaneHeight: CGFloat

    func save(identifier: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: key(identifier: identifier))
    }

    static func load(identifier: String) -> VerticalSplitHeightSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key(identifier: identifier)) else { return nil }
        return try? JSONDecoder().decode(VerticalSplitHeightSnapshot.self, from: data)
    }

    private func key(identifier: String) -> String {
        Self.key(identifier: identifier)
    }

    private static func key(identifier: String) -> String {
        "Paulinche.VerticalSplitView.\(identifier)"
    }
}

private extension NSView {
    func firstSuperview<T: NSView>(of type: T.Type) -> T? {
        var view = superview
        while let currentView = view {
            if let typedView = currentView as? T {
                return typedView
            }
            view = currentView.superview
        }
        return nil
    }
}
