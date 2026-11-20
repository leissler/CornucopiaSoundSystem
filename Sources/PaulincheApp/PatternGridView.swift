import AppKit
import PaulincheCore
import SwiftUI

struct PatternGridView: View {
    @Bindable var model: PaulincheAppModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        PaulinchePerformanceDiagnostics.measure("PatternGridView.body") {
        PatternGridCanvas(
            rows: rows,
            ghostFlags: ghostFlags,
            waveformLanes: waveformLanes,
            channelCount: model.song.channelCount,
            cursor: model.cursor,
            selectedPatternColumn: model.selectedPatternColumn,
            selectedPatternEvents: model.selectedPatternEvents,
            isPlaying: model.playback.isPlaying,
            isDark: colorScheme == .dark,
            channelSeparationStyle: model.patternChannelSeparationStyle,
            waveformLaneDisplayMode: model.patternWaveformLaneDisplayMode,
            mutedChannels: model.playback.mutedChannels,
            soloedChannels: model.playback.soloedChannels,
            selectedInstrumentSummary: selectedInstrumentSummary
        ) { row, channel, field, extendingRange, allChannels in
            model.selectPatternCell(
                row: row,
                channel: channel,
                field: field,
                extendingRange: extendingRange,
                allChannels: allChannels
            )
        } selectRow: { row in
            model.selectPatternRow(row: row)
        } selectEventRange: { anchorRow, currentRow, anchorChannel, currentChannel, allChannels in
            model.updateMousePatternEventSelection(
                anchorRow: anchorRow,
                currentRow: currentRow,
                anchorChannel: anchorChannel,
                currentChannel: currentChannel,
                allChannels: allChannels
            )
        } selectColumn: { channel, field in
            model.focusTrackerArea(.pattern)
            model.execute(
                .togglePatternColumnSelection,
                payload: .patternColumnSelection(PatternColumnSelection(channel: channel, field: field))
            )
        } focusPattern: {
            model.focusTrackerArea(.pattern)
        } selectHeaderChannel: { channel in
            model.focusTrackerArea(.pattern)
            model.execute(.selectChannel, payload: .integer(channel))
        } selectEntireChannel: { channel in
            model.selectEntirePatternChannel(channel)
        } clearEntireChannel: { channel in
            model.clearEntirePatternChannel(channel)
        } showColumnMenu: { channel, field in
            model.focusTrackerArea(.pattern)
            let selection = PatternColumnSelection(channel: channel, field: field)
            if model.selectedPatternColumn != selection {
                model.execute(.togglePatternColumnSelection, payload: .patternColumnSelection(selection))
            }
        } replaceSelectedPatternInstrumentColumn: {
            model.execute(.replaceSelectedPatternInstrumentColumn)
        } nudgeNoteColumnRows: { delta in
            model.execute(.nudgeNoteColumnRows, payload: .integer(delta))
        } movePatternCell: { sourceRow, sourceChannel, destinationRow, destinationChannel in
            model.execute(.movePatternCell, payload: .patternCellMove(PatternCellMovePayload(
                sourceRow: sourceRow,
                sourceChannel: sourceChannel,
                destinationRow: destinationRow,
                destinationChannel: destinationChannel
            )))
        } continuePattern: { row, channel in
            model.continuePattern(row: row, channel: channel)
        } applyCompositionRecipe: { recipe, row, channel in
            model.applyPatternComposition(recipe, row: row, channel: channel)
        } presentModulationEditor: { kind, row, channel in
            model.presentPatternModulationEditor(kind, row: row, channel: channel)
        } presentGateEditor: { row, channel in
            model.presentPatternGateEditor(row: row, channel: channel)
        } presentDelayEditor: { row, channel in
            model.presentPatternDelayEditor(row: row, channel: channel)
        } openInstrumentEditorForCell: { row, channel in
            model.openInstrumentEditorForPatternCell(row: row, channel: channel)
        } toggleMute: { channel in
            model.focusTrackerArea(.pattern)
            model.execute(.toggleChannelMute, payload: .integer(channel))
        } toggleSolo: { channel in
            model.focusTrackerArea(.pattern)
            model.execute(.toggleChannelSolo, payload: .integer(channel))
        }
        .padding(Design.Spacing.focusInset)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(alignment: .topLeading) {
            if model.focusedTrackerArea == .pattern {
                FocusedPaneOverlay()
            }
        }
        .popover(item: $model.pendingPatternModulationEditor, arrowEdge: .trailing) { editor in
            PatternModulationEditorView(
                editor: editor,
                apply: { model.commitPatternModulationEditor(editor) },
                cancel: { model.pendingPatternModulationEditor = nil }
            )
        }
        .popover(item: $model.pendingPatternGateEditor, arrowEdge: .trailing) { editor in
            PatternGateEditorView(
                editor: editor,
                isPreviewing: model.isPatternGatePreviewPlaying,
                preview: {
                    model.execute(
                        .previewPatternGate,
                        payload: .patternGatePreview(editor.previewRequest)
                    )
                },
                stopPreview: { model.execute(.stopPatternGatePreview) },
                apply: { model.commitPatternGateEditor(editor) },
                cancel: { model.dismissPatternGateEditor() }
            )
        }
        .popover(item: $model.pendingPatternDelayEditor, arrowEdge: .trailing) { editor in
            PatternDelayEditorView(
                editor: editor,
                apply: { model.commitPatternDelayEditor(editor) },
                cancel: { model.pendingPatternDelayEditor = nil }
            )
        }
        .confirmationDialog(
            "Overwrite Existing Pattern Data?",
            isPresented: Binding(
                get: { model.pendingPatternCompositionConflict != nil },
                set: { isPresented in
                    if !isPresented {
                        // SwiftUI may dismiss the presentation before running
                        // its button action. Defer cancellation so Overwrite
                        // can consume the pending plan first.
                        Task { @MainActor in
                            model.cancelPatternCompositionConflict()
                        }
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Overwrite", role: .destructive) {
                model.confirmPatternCompositionConflict()
            }
            Button("Cancel", role: .cancel) {
                model.cancelPatternCompositionConflict()
            }
        } message: {
            if let conflict = model.pendingPatternCompositionConflict {
                Text(model.patternCompositionConflictMessage(conflict))
            }
        }
        }
    }

    private var rows: [PatternRow] {
        guard let patternIndex = model.currentPatternIndex else { return [] }
        return model.song.patterns[patternIndex].rows
    }

    private var ghostFlags: [PatternGhostFlag] {
        model.patternGhostFlags()
    }

    private var waveformLanes: PatternWaveformLaneSnapshot {
        model.patternWaveformLanes()
    }

    private var selectedInstrumentSummary: String? {
        guard let selectedInstrument = model.selectedInstrument,
              model.song.instruments.indices.contains(selectedInstrument)
        else { return nil }
        return "#\(selectedInstrument + 1) \(model.song.instruments[selectedInstrument].name)"
    }
}

private struct PatternGridCanvas: NSViewRepresentable {
    var rows: [PatternRow]
    var ghostFlags: [PatternGhostFlag]
    var waveformLanes: PatternWaveformLaneSnapshot
    var channelCount: Int
    var cursor: TrackerCursor
    var selectedPatternColumn: PatternColumnSelection?
    var selectedPatternEvents: PatternEventSelection?
    var isPlaying: Bool
    var isDark: Bool
    var channelSeparationStyle: PatternChannelSeparationStyle
    var waveformLaneDisplayMode: PatternWaveformLaneDisplayMode
    var mutedChannels: Set<Int>
    var soloedChannels: Set<Int>
    var selectedInstrumentSummary: String?
    var selectCell: (Int, Int, TrackerField?, Bool, Bool) -> Void
    var selectRow: (Int) -> Void
    var selectEventRange: (Int, Int, Int, Int, Bool) -> Void
    var selectColumn: (Int, TrackerField) -> Void
    var focusPattern: () -> Void
    var selectHeaderChannel: (Int) -> Void
    var selectEntireChannel: (Int) -> Void
    var clearEntireChannel: (Int) -> Void
    var showColumnMenu: (Int, TrackerField) -> Void
    var replaceSelectedPatternInstrumentColumn: () -> Void
    var nudgeNoteColumnRows: (Int) -> Void
    var movePatternCell: (Int, Int, Int, Int) -> Void
    var continuePattern: (Int, Int) -> Void
    var applyCompositionRecipe: (PatternCompositionRecipe, Int, Int) -> Void
    var presentModulationEditor: (PatternModulationKind, Int, Int) -> Void
    var presentGateEditor: (Int, Int) -> Void
    var presentDelayEditor: (Int, Int) -> Void
    var openInstrumentEditorForCell: (Int, Int) -> Void
    var toggleMute: (Int) -> Void
    var toggleSolo: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            selectCell: selectCell,
            selectRow: selectRow,
            selectEventRange: selectEventRange,
            selectColumn: selectColumn,
            focusPattern: focusPattern,
            selectHeaderChannel: selectHeaderChannel,
            selectEntireChannel: selectEntireChannel,
            clearEntireChannel: clearEntireChannel,
            showColumnMenu: showColumnMenu,
            replaceSelectedPatternInstrumentColumn: replaceSelectedPatternInstrumentColumn,
            nudgeNoteColumnRows: nudgeNoteColumnRows,
            movePatternCell: movePatternCell,
            continuePattern: continuePattern,
            applyCompositionRecipe: applyCompositionRecipe,
            presentModulationEditor: presentModulationEditor,
            presentGateEditor: presentGateEditor,
            presentDelayEditor: presentDelayEditor,
            openInstrumentEditorForCell: openInstrumentEditorForCell,
            toggleMute: toggleMute,
            toggleSolo: toggleSolo
        )
    }

    func makeNSView(context: Context) -> PatternGridContainerView {
        let view = PatternGridContainerView()
        view.headerView.coordinator = context.coordinator
        view.documentView.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ view: PatternGridContainerView, context: Context) {
        PaulinchePerformanceDiagnostics.measureAndReport("PatternGridCanvas.updateNSView", thresholdMs: 8, context: "R\(cursor.row)") {
            context.coordinator.selectCell = selectCell
            context.coordinator.selectRow = selectRow
            context.coordinator.selectEventRange = selectEventRange
            context.coordinator.selectColumn = selectColumn
            context.coordinator.focusPattern = focusPattern
            context.coordinator.selectHeaderChannel = selectHeaderChannel
            context.coordinator.selectEntireChannel = selectEntireChannel
            context.coordinator.clearEntireChannel = clearEntireChannel
            context.coordinator.showColumnMenu = showColumnMenu
            context.coordinator.replaceSelectedPatternInstrumentColumn = replaceSelectedPatternInstrumentColumn
            context.coordinator.nudgeNoteColumnRows = nudgeNoteColumnRows
            context.coordinator.movePatternCell = movePatternCell
            context.coordinator.continuePattern = continuePattern
            context.coordinator.applyCompositionRecipe = applyCompositionRecipe
            context.coordinator.presentModulationEditor = presentModulationEditor
            context.coordinator.presentGateEditor = presentGateEditor
            context.coordinator.presentDelayEditor = presentDelayEditor
            context.coordinator.openInstrumentEditorForCell = openInstrumentEditorForCell
            context.coordinator.toggleMute = toggleMute
            context.coordinator.toggleSolo = toggleSolo

            view.update(
                rows: rows,
                ghostFlags: ghostFlags,
                waveformLanes: waveformLanes,
                channelCount: channelCount,
                cursor: cursor,
                selectedPatternColumn: selectedPatternColumn,
                selectedPatternEvents: selectedPatternEvents,
                isPlaying: isPlaying,
                isDark: isDark,
                channelSeparationStyle: channelSeparationStyle,
                waveformLaneDisplayMode: waveformLaneDisplayMode,
                mutedChannels: mutedChannels,
                soloedChannels: soloedChannels,
                selectedInstrumentSummary: selectedInstrumentSummary
            )
            view.pinDocumentTopAfterInitialLayoutIfNeeded(cursor: cursor, previousCursor: context.coordinator.previousCursor)
            view.documentView.scrollCursorIfNeeded(in: view.scrollView, previousCursor: context.coordinator.previousCursor)
            context.coordinator.previousCursor = cursor
        }
    }

    final class Coordinator {
        var selectCell: (Int, Int, TrackerField?, Bool, Bool) -> Void
        var selectRow: (Int) -> Void
        var selectEventRange: (Int, Int, Int, Int, Bool) -> Void
        var selectColumn: (Int, TrackerField) -> Void
        var focusPattern: () -> Void
        var selectHeaderChannel: (Int) -> Void
        var selectEntireChannel: (Int) -> Void
        var clearEntireChannel: (Int) -> Void
        var showColumnMenu: (Int, TrackerField) -> Void
        var replaceSelectedPatternInstrumentColumn: () -> Void
        var nudgeNoteColumnRows: (Int) -> Void
        var movePatternCell: (Int, Int, Int, Int) -> Void
        var continuePattern: (Int, Int) -> Void
        var applyCompositionRecipe: (PatternCompositionRecipe, Int, Int) -> Void
        var presentModulationEditor: (PatternModulationKind, Int, Int) -> Void
        var presentGateEditor: (Int, Int) -> Void
        var presentDelayEditor: (Int, Int) -> Void
        var openInstrumentEditorForCell: (Int, Int) -> Void
        var toggleMute: (Int) -> Void
        var toggleSolo: (Int) -> Void
        var previousCursor: TrackerCursor?

        init(
            selectCell: @escaping (Int, Int, TrackerField?, Bool, Bool) -> Void,
            selectRow: @escaping (Int) -> Void,
            selectEventRange: @escaping (Int, Int, Int, Int, Bool) -> Void,
            selectColumn: @escaping (Int, TrackerField) -> Void,
            focusPattern: @escaping () -> Void,
            selectHeaderChannel: @escaping (Int) -> Void,
            selectEntireChannel: @escaping (Int) -> Void,
            clearEntireChannel: @escaping (Int) -> Void,
            showColumnMenu: @escaping (Int, TrackerField) -> Void,
            replaceSelectedPatternInstrumentColumn: @escaping () -> Void,
            nudgeNoteColumnRows: @escaping (Int) -> Void,
            movePatternCell: @escaping (Int, Int, Int, Int) -> Void,
            continuePattern: @escaping (Int, Int) -> Void,
            applyCompositionRecipe: @escaping (PatternCompositionRecipe, Int, Int) -> Void,
            presentModulationEditor: @escaping (PatternModulationKind, Int, Int) -> Void,
            presentGateEditor: @escaping (Int, Int) -> Void,
            presentDelayEditor: @escaping (Int, Int) -> Void,
            openInstrumentEditorForCell: @escaping (Int, Int) -> Void,
            toggleMute: @escaping (Int) -> Void,
            toggleSolo: @escaping (Int) -> Void
        ) {
            self.selectCell = selectCell
            self.selectRow = selectRow
            self.selectEventRange = selectEventRange
            self.selectColumn = selectColumn
            self.focusPattern = focusPattern
            self.selectHeaderChannel = selectHeaderChannel
            self.selectEntireChannel = selectEntireChannel
            self.clearEntireChannel = clearEntireChannel
            self.showColumnMenu = showColumnMenu
            self.replaceSelectedPatternInstrumentColumn = replaceSelectedPatternInstrumentColumn
            self.nudgeNoteColumnRows = nudgeNoteColumnRows
            self.movePatternCell = movePatternCell
            self.continuePattern = continuePattern
            self.applyCompositionRecipe = applyCompositionRecipe
            self.presentModulationEditor = presentModulationEditor
            self.presentGateEditor = presentGateEditor
            self.presentDelayEditor = presentDelayEditor
            self.openInstrumentEditorForCell = openInstrumentEditorForCell
            self.toggleMute = toggleMute
            self.toggleSolo = toggleSolo
        }
    }
}

private enum PatternGridMetrics {
    static let channelHeaderHeight: CGFloat = 38
    static let fieldHeaderHeight: CGFloat = 24
    static let headerHeight: CGFloat = channelHeaderHeight + fieldHeaderHeight
    static let rowHeight: CGFloat = 24
    static let rowHeaderLabelWidth: CGFloat = 48
    static let mixLaneWidth: CGFloat = 16
    static let mixLaneGap: CGFloat = 6
    static let rowHeaderWidth: CGFloat = rowHeaderLabelWidth + mixLaneGap + mixLaneWidth
    static let waveformLaneWidth: CGFloat = 18
    static let waveformLaneGap: CGFloat = 6
    static let channelWidth: CGFloat = 200
    static let cellHorizontalPadding: CGFloat = 8
    static let fieldSpacing: CGFloat = 6

    static func width(for field: TrackerField) -> CGFloat {
        switch field {
            case .note: 38
            case .instrument: 26
            case .volume: 26
            case .effectCommand: 18
            case .effectArgument: 28
        }
    }

    static func fieldStartX(in channelRect: NSRect) -> CGFloat {
        channelRect.minX + cellHorizontalPadding + waveformLaneWidth + waveformLaneGap
    }

    static func waveformLaneRect(in channelRect: NSRect, y: CGFloat, height: CGFloat) -> NSRect {
        NSRect(
            x: channelRect.minX + cellHorizontalPadding,
            y: y,
            width: waveformLaneWidth,
            height: height
        )
    }

    static func mixLaneRect(y: CGFloat, height: CGFloat) -> NSRect {
        NSRect(
            x: rowHeaderLabelWidth + mixLaneGap,
            y: y,
            width: mixLaneWidth,
            height: height
        )
    }

    static func fieldRects(in channelRect: NSRect, rowY: CGFloat, height: CGFloat) -> [(field: TrackerField, rect: NSRect)] {
        var x = fieldStartX(in: channelRect)
        return TrackerField.allCases.map { field in
            let rect = NSRect(x: x, y: rowY, width: width(for: field), height: height)
            x += rect.width + fieldSpacing
            return (field, rect)
        }
    }

    static func field(at point: NSPoint, in channelRect: NSRect, rowY: CGFloat, height: CGFloat) -> TrackerField? {
        fieldRects(in: channelRect, rowY: rowY, height: height).first { item in
            item.rect.insetBy(dx: -fieldSpacing * 0.5, dy: -3).contains(point)
        }?.field
    }
}

private final class PatternGridContainerView: NSView {
    fileprivate let scrollView: NSScrollView
    fileprivate let documentView: PatternGridDocumentView

    fileprivate let headerView: PatternGridHeaderView
    private var pendingInitialTopPinAttempts = 0

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        self.headerView = PatternGridHeaderView()
        self.documentView = PatternGridDocumentView()
        self.scrollView = NSScrollView()
        super.init(frame: frameRect)

        scrollView.documentView = documentView
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsetsZero
        scrollView.contentView.postsBoundsChangedNotifications = true

        addSubview(headerView)
        addSubview(scrollView)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(contentBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func layout() {
        super.layout()
        let headerHeight = PatternGridMetrics.headerHeight
        headerView.frame = NSRect(x: 0, y: 0, width: bounds.width, height: headerHeight)
        scrollView.frame = NSRect(x: 0, y: headerHeight, width: bounds.width, height: max(0, bounds.height - headerHeight))
        if pendingInitialTopPinAttempts > 0 {
            scheduleDocumentTopPin()
        }
    }

    func update(
        rows: [PatternRow],
        ghostFlags: [PatternGhostFlag],
        waveformLanes: PatternWaveformLaneSnapshot,
        channelCount: Int,
        cursor: TrackerCursor,
        selectedPatternColumn: PatternColumnSelection?,
        selectedPatternEvents: PatternEventSelection?,
        isPlaying: Bool,
        isDark: Bool,
        channelSeparationStyle: PatternChannelSeparationStyle,
        waveformLaneDisplayMode: PatternWaveformLaneDisplayMode,
        mutedChannels: Set<Int>,
        soloedChannels: Set<Int>,
        selectedInstrumentSummary: String?
    ) {
        let normalizedChannelCount = max(1, channelCount)
        PaulinchePerformanceDiagnostics.measure("PatternGridHeader.update") {
            headerView.update(
                channelCount: normalizedChannelCount,
                cursor: cursor,
                selectedPatternColumn: selectedPatternColumn,
                isDark: isDark,
                channelSeparationStyle: channelSeparationStyle,
                mutedChannels: mutedChannels,
                soloedChannels: soloedChannels,
                selectedInstrumentSummary: selectedInstrumentSummary,
                visibleX: scrollView.contentView.bounds.minX
            )
        }
        PaulinchePerformanceDiagnostics.measure("PatternGridDocument.update") {
            documentView.update(
                rows: rows,
                ghostFlags: ghostFlags,
                waveformLanes: waveformLanes,
                channelCount: normalizedChannelCount,
                cursor: cursor,
                selectedPatternColumn: selectedPatternColumn,
                selectedPatternEvents: selectedPatternEvents,
                isPlaying: isPlaying,
                isDark: isDark,
                channelSeparationStyle: channelSeparationStyle,
                waveformLaneDisplayMode: waveformLaneDisplayMode
            )
        }
    }

    func pinDocumentTopAfterInitialLayoutIfNeeded(cursor: TrackerCursor, previousCursor: TrackerCursor?) {
        guard previousCursor == nil, cursor.row == 0 else { return }
        pendingInitialTopPinAttempts = 4
        scheduleDocumentTopPin()
    }

    private func scheduleDocumentTopPin() {
        DispatchQueue.main.async { [weak self] in
            self?.pinDocumentTopIfNeeded()
        }
    }

    private func pinDocumentTopIfNeeded() {
        guard pendingInitialTopPinAttempts > 0 else { return }
        pendingInitialTopPinAttempts -= 1
        let currentOrigin = scrollView.contentView.bounds.origin
        if currentOrigin.y != 0 {
            scrollView.contentView.setBoundsOrigin(NSPoint(x: currentOrigin.x, y: 0))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        if pendingInitialTopPinAttempts > 0 {
            scheduleDocumentTopPin()
        }
    }

    @objc private func contentBoundsDidChange(_ notification: Notification) {
        headerView.visibleX = scrollView.contentView.bounds.minX
    }
}

private final class PatternGridHeaderView: NSView {
    fileprivate weak var coordinator: PatternGridCanvas.Coordinator?

    var visibleX: CGFloat = 0 {
        didSet {
            if oldValue != visibleX {
                needsDisplay = true
                window?.invalidateCursorRects(for: self)
            }
        }
    }

    private var channelCount = 0
    private var activeChannel = 0
    private var selectedPatternColumn: PatternColumnSelection?
    private var isDark = false
    private var channelSeparationStyle = PatternChannelSeparationStyle.verticalRules
    private var mutedChannels: Set<Int> = []
    private var soloedChannels: Set<Int> = []
    private var selectedInstrumentSummary: String?
    private var contextMenuChannel: Int?
    private var toolTipTags: [NSView.ToolTipTag] = []
    private let toolTipOwner = PatternGridToolTipOwner()
    private var cachedFieldSymbolImages: [String: NSImage] = [:]
    private let cachedHeaderAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]
    private let cachedButtonAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
        .foregroundColor: NSColor.labelColor,
    ]
    private let cachedSelectedButtonAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 10, weight: .bold),
        .foregroundColor: NSColor.white,
    ]
    private let cachedFieldHeaderAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 9, weight: .bold),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    func update(
        channelCount: Int,
        cursor: TrackerCursor,
        selectedPatternColumn: PatternColumnSelection?,
        isDark: Bool,
        channelSeparationStyle: PatternChannelSeparationStyle,
        mutedChannels: Set<Int>,
        soloedChannels: Set<Int>,
        selectedInstrumentSummary: String?,
        visibleX: CGFloat
    ) {
        PaulinchePerformanceDiagnostics.measure("PatternGridHeaderView.update") {
        let normalizedChannelCount = max(1, channelCount)
        let normalizedActiveChannel = min(normalizedChannelCount - 1, max(0, cursor.channel))
        let normalizedMutedChannels = Self.normalizedChannels(mutedChannels, channelCount: normalizedChannelCount)
        let normalizedSoloedChannels = Self.normalizedChannels(soloedChannels, channelCount: normalizedChannelCount)
        let normalizedSelection = selectedPatternColumn.map {
            PatternColumnSelection(channel: min(normalizedChannelCount - 1, max(0, $0.channel)), field: $0.field)
        }
        guard self.channelCount != normalizedChannelCount ||
              self.activeChannel != normalizedActiveChannel ||
              self.selectedPatternColumn != normalizedSelection ||
              self.isDark != isDark ||
              self.channelSeparationStyle != channelSeparationStyle ||
              self.mutedChannels != normalizedMutedChannels ||
              self.soloedChannels != normalizedSoloedChannels ||
              self.selectedInstrumentSummary != selectedInstrumentSummary ||
              self.visibleX != visibleX
        else { return }

        self.channelCount = normalizedChannelCount
        self.activeChannel = normalizedActiveChannel
        self.selectedPatternColumn = normalizedSelection
        self.isDark = isDark
        self.channelSeparationStyle = channelSeparationStyle
        self.mutedChannels = normalizedMutedChannels
        self.soloedChannels = normalizedSoloedChannels
        self.selectedInstrumentSummary = selectedInstrumentSummary
        self.visibleX = visibleX
        needsDisplay = true
        rebuildInteractionRects()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        PaulinchePerformanceDiagnostics.measure("PatternGridHeaderView.draw") {
        let headerHeight = PatternGridMetrics.headerHeight
        NSColor.controlBackgroundColor.setFill()
        dirtyRect.fill()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.translateBy(x: -visibleX, y: 0)
        let documentVisibleRect = NSRect(x: visibleX, y: 0, width: bounds.width, height: headerHeight)
        drawChannelBackgrounds(documentVisibleRect)

        drawText(
            "ROW",
            in: NSRect(x: 0, y: 0, width: PatternGridMetrics.rowHeaderLabelWidth, height: PatternGridMetrics.channelHeaderHeight),
            attributes: cachedHeaderAttributes,
            insetX: 0
        )
        drawWaveformHeaderGuide(
            in: PatternGridMetrics.mixLaneRect(y: PatternGridMetrics.channelHeaderHeight, height: PatternGridMetrics.fieldHeaderHeight)
        )
        for channel in visibleChannelRange(in: documentVisibleRect) {
            let rect = channelRect(channel: channel, rowY: 0, height: headerHeight)
            let channelHeaderRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: PatternGridMetrics.channelHeaderHeight)
            let labelRect = channelLabelRect(in: channelHeaderRect)
            let isActiveChannel = channel == activeChannel
            if isActiveChannel {
                drawActiveHeaderCue(in: labelRect)
            }
            drawText("CH\(channel + 1)", in: labelRect, attributes: channelHeaderAttributes(active: isActiveChannel), insetX: 0)
            drawButton("S", in: soloButtonRect(channelRect: channelHeaderRect), active: soloedChannels.contains(channel), kind: .solo)
            drawButton("M", in: muteButtonRect(channelRect: channelHeaderRect), active: mutedChannels.contains(channel), kind: .mute)
            drawWaveformHeaderGuide(
                in: PatternGridMetrics.waveformLaneRect(
                    in: rect,
                    y: PatternGridMetrics.channelHeaderHeight,
                    height: PatternGridMetrics.fieldHeaderHeight
                )
            )
            drawFieldHeaders(channel: channel, channelRect: rect)
        }
        drawChannelRules(documentVisibleRect)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: headerHeight - 1, width: bounds.width, height: 1).fill()
        }
    }

    override func mouseDown(with event: NSEvent) {
        handleMouseEvent(event, presentingMenu: false)
    }

    override func rightMouseDown(with event: NSEvent) {
        handleMouseEvent(event, presentingMenu: true)
    }

    private func handleMouseEvent(_ event: NSEvent, presentingMenu: Bool) {
        window?.makeFirstResponder(self)
        coordinator?.focusPattern()
        let point = convert(event.locationInWindow, from: nil)
        let documentPoint = NSPoint(x: point.x + visibleX, y: point.y)
        let channel = Int((documentPoint.x - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)
        guard channel >= 0, channel < channelCount else { return }
        coordinator?.selectHeaderChannel(channel)
        let rect = channelRect(channel: channel, rowY: 0, height: PatternGridMetrics.headerHeight)
        let channelHeaderRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: PatternGridMetrics.channelHeaderHeight)
        if let field = field(at: documentPoint, in: rect) {
            if presentingMenu {
                coordinator?.showColumnMenu(channel, field)
                presentMenu(for: field, event: event)
            } else {
                coordinator?.selectColumn(channel, field)
            }
        } else if soloButtonRect(channelRect: channelHeaderRect).contains(documentPoint) {
            coordinator?.toggleSolo(channel)
        } else if muteButtonRect(channelRect: channelHeaderRect).contains(documentPoint) {
            coordinator?.toggleMute(channel)
        } else if presentingMenu {
            contextMenuChannel = channel
            presentChannelMenu(event: event)
        }
    }

    private func presentChannelMenu(event: NSEvent) {
        let menu = NSMenu(title: "Channel Actions")
        let selectItem = NSMenuItem(
            title: "Select Entire Channel",
            action: #selector(selectEntireChannelFromContextMenu(_:)),
            keyEquivalent: ""
        )
        selectItem.target = self
        menu.addItem(selectItem)
        menu.addItem(.separator())
        let clearItem = NSMenuItem(
            title: "Clear Channel Contents",
            action: #selector(clearEntireChannelFromContextMenu(_:)),
            keyEquivalent: ""
        )
        clearItem.target = self
        menu.addItem(clearItem)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func selectEntireChannelFromContextMenu(_ sender: NSMenuItem) {
        guard let contextMenuChannel else { return }
        coordinator?.selectEntireChannel(contextMenuChannel)
    }

    @objc private func clearEntireChannelFromContextMenu(_ sender: NSMenuItem) {
        guard let contextMenuChannel else { return }
        coordinator?.clearEntireChannel(contextMenuChannel)
    }

    private func presentMenu(for field: TrackerField, event: NSEvent) {
        let menu = NSMenu()
        switch field {
            case .note:
                let downItem = NSMenuItem(title: "Nudge -", action: #selector(nudgeNoteColumnDown(_:)), keyEquivalent: "")
                downItem.target = self
                menu.addItem(downItem)
                let upItem = NSMenuItem(title: "Nudge +", action: #selector(nudgeNoteColumnUp(_:)), keyEquivalent: "")
                upItem.target = self
                menu.addItem(upItem)
            case .instrument:
                let title = selectedInstrumentSummary.map { "Replace Column with \($0)" } ?? "Replace Column with Selected Instrument"
                let item = NSMenuItem(title: title, action: #selector(replaceSelectedPatternInstrumentColumn(_:)), keyEquivalent: "")
                item.target = self
                item.isEnabled = selectedInstrumentSummary != nil
                menu.addItem(item)
            default:
                let item = NSMenuItem(title: "\(field.title) Column Actions", action: nil, keyEquivalent: "")
                item.isEnabled = false
                menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func replaceSelectedPatternInstrumentColumn(_ sender: NSMenuItem) {
        coordinator?.replaceSelectedPatternInstrumentColumn()
    }

    @objc private func nudgeNoteColumnDown(_ sender: NSMenuItem) {
        coordinator?.nudgeNoteColumnRows(-1)
    }

    @objc private func nudgeNoteColumnUp(_ sender: NSMenuItem) {
        coordinator?.nudgeNoteColumnRows(1)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        rebuildInteractionRects()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        rebuildInteractionRects()
    }

    private func rebuildInteractionRects() {
        clearToolTips()
        guard channelCount > 0 else { return }
        let visibleRect = NSRect(x: visibleX, y: 0, width: bounds.width, height: PatternGridMetrics.headerHeight)
        for channel in visibleChannelRange(in: visibleRect) {
            let rect = channelRect(channel: channel, rowY: 0, height: PatternGridMetrics.headerHeight)
            let channelHeaderRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: PatternGridMetrics.channelHeaderHeight)
            addInteractiveRect(
                viewRect(forDocumentRect: channelLabelRect(in: channelHeaderRect)),
                toolTip: "Channel \(channel + 1). Right-click for channel actions."
            )
            addInteractiveRect(
                viewRect(forDocumentRect: soloButtonRect(channelRect: channelHeaderRect)),
                toolTip: "Solo channel \(channel + 1)"
            )
            addInteractiveRect(
                viewRect(forDocumentRect: muteButtonRect(channelRect: channelHeaderRect)),
                toolTip: "Mute channel \(channel + 1)"
            )
            for item in fieldHeaderRects(in: rect) {
                addInteractiveRect(
                    viewRect(forDocumentRect: item.rect),
                    toolTip: "\(item.field.title) column, channel \(channel + 1). Right-click for column actions."
                )
            }
        }
    }

    private func addInteractiveRect(_ rect: NSRect, toolTip: String) {
        addCursorRect(rect, cursor: .pointingHand)
        let tag = addToolTip(rect, owner: toolTipOwner, userData: nil)
        toolTipTags.append(tag)
        toolTipOwner.texts[tag] = toolTip
    }

    private func clearToolTips() {
        for tag in toolTipTags {
            removeToolTip(tag)
        }
        toolTipTags.removeAll()
        toolTipOwner.texts.removeAll()
    }

    private func drawChannelBackgrounds(_ rect: NSRect) {
        guard channelSeparationStyle == .alternatingBackgrounds else { return }
        for channel in visibleChannelRange(in: rect) where channel.isMultiple(of: 2) == false {
            channelTintColor.setFill()
            channelRect(channel: channel, rowY: 0, height: PatternGridMetrics.headerHeight).fill()
        }
    }

    private func drawChannelRules(_ rect: NSRect) {
        guard channelSeparationStyle == .verticalRules else { return }
        channelRuleColor.setFill()
        for channel in visibleChannelRange(in: rect) where channel > 0 {
            let x = PatternGridMetrics.rowHeaderWidth + CGFloat(channel) * PatternGridMetrics.channelWidth
            NSRect(x: x, y: 0, width: 1, height: PatternGridMetrics.headerHeight).fill()
        }
    }

    private func drawText(_ value: String, in rect: NSRect, attributes: [NSAttributedString.Key: Any], insetX: CGFloat) {
        let attributed = value as NSString
        let size = attributed.size(withAttributes: attributes)
        let textRect = NSRect(
            x: rect.minX + insetX,
            y: rect.minY + max(0, (rect.height - size.height) * 0.5),
            width: rect.width - insetX,
            height: size.height
        )
        attributed.draw(in: textRect, withAttributes: attributes)
    }

    private func drawActiveHeaderCue(in rect: NSRect) {
        let cueRect = rect.insetBy(dx: -5, dy: 7)
        let path = NSBezierPath(roundedRect: cueRect, xRadius: 4, yRadius: 4)
        activeHeaderBackgroundColor.setFill()
        path.fill()
        activeHeaderBorderColor.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func drawFieldHeaders(channel: Int, channelRect: NSRect) {
        for item in fieldHeaderRects(in: channelRect) {
            let isSelected = selectedPatternColumn == PatternColumnSelection(channel: channel, field: item.field)
            drawFieldHeaderButton(
                item.field.headerGlyph,
                symbolName: item.field.headerSymbolName,
                in: item.rect,
                selected: isSelected
            )
        }
    }

    private func drawFieldHeaderButton(_ fallback: String, symbolName: String, in rect: NSRect, selected: Bool) {
        let roundedRect = rect.insetBy(dx: 1, dy: 2)
        let path = NSBezierPath(roundedRect: roundedRect, xRadius: 4, yRadius: 4)
        fieldHeaderBackgroundColor(selected: selected).setFill()
        path.fill()
        fieldHeaderBorderColor(selected: selected).setStroke()
        path.lineWidth = selected ? 1.2 : 1
        path.stroke()

        if let configuredImage = cachedFieldHeaderImage(symbolName: symbolName, fallback: fallback, selected: selected) {
            let imageSize = NSSize(width: min(13, roundedRect.width - 6), height: min(13, roundedRect.height - 6))
            let imageRect = NSRect(
                x: roundedRect.midX - imageSize.width * 0.5,
                y: roundedRect.midY - imageSize.height * 0.5,
                width: imageSize.width,
                height: imageSize.height
            )
            configuredImage.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1)
            return
        }

        let attributes = selected ? selectedFieldHeaderAttributes : cachedFieldHeaderAttributes
        let attributed = fallback as NSString
        let size = attributed.size(withAttributes: attributes)
        attributed.draw(
            in: NSRect(
                x: roundedRect.midX - size.width * 0.5,
                y: roundedRect.midY - size.height * 0.5,
                width: size.width,
                height: size.height
            ),
            withAttributes: attributes
        )
    }

    private enum HeaderButtonKind {
        case solo
        case mute
    }

    private func drawButton(_ value: String, in rect: NSRect, active: Bool, kind: HeaderButtonKind) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        buttonBackgroundColor(active: active, kind: kind).setFill()
        path.fill()
        buttonBorderColor(active: active, kind: kind).setStroke()
        path.lineWidth = active ? 1.2 : 1
        path.stroke()

        let attributes = active ? cachedSelectedButtonAttributes : cachedButtonAttributes
        let attributed = value as NSString
        let size = attributed.size(withAttributes: attributes)
        let textRect = NSRect(
            x: rect.midX - size.width * 0.5,
            y: rect.midY - size.height * 0.5,
            width: size.width,
            height: size.height
        )
        attributed.draw(in: textRect, withAttributes: attributes)
    }

    private func channelLabelRect(in rect: NSRect) -> NSRect {
        NSRect(
            x: rect.minX + PatternGridMetrics.cellHorizontalPadding,
            y: rect.minY,
            width: 54,
            height: rect.height
        )
    }

    // Hardware and KK remote order the channel toggles M before S, so the app mirrors it.
    private func muteButtonRect(channelRect rect: NSRect) -> NSRect {
        let size = NSSize(width: 24, height: 20)
        return NSRect(
            x: rect.maxX - PatternGridMetrics.cellHorizontalPadding - size.width * 2 - 5,
            y: rect.midY - size.height * 0.5,
            width: size.width,
            height: size.height
        )
    }

    private func soloButtonRect(channelRect rect: NSRect) -> NSRect {
        let size = NSSize(width: 24, height: 20)
        return NSRect(
            x: rect.maxX - PatternGridMetrics.cellHorizontalPadding - size.width,
            y: rect.midY - size.height * 0.5,
            width: size.width,
            height: size.height
        )
    }

    private func fieldHeaderRects(in channelRect: NSRect) -> [(field: TrackerField, rect: NSRect)] {
        PatternGridMetrics.fieldRects(
            in: channelRect,
            rowY: PatternGridMetrics.channelHeaderHeight,
            height: PatternGridMetrics.fieldHeaderHeight
        )
    }

    private func drawWaveformHeaderGuide(in rect: NSRect) {
        Design.PatternWaveformLane.guide(isDark: isDark).setFill()
        NSRect(x: rect.midX - 0.5, y: rect.minY + 4, width: 1, height: max(1, rect.height - 8)).fill()
    }

    private func field(at point: NSPoint, in channelRect: NSRect) -> TrackerField? {
        guard point.y >= PatternGridMetrics.channelHeaderHeight else { return nil }
        return PatternGridMetrics.field(
            at: point,
            in: channelRect,
            rowY: PatternGridMetrics.channelHeaderHeight,
            height: PatternGridMetrics.fieldHeaderHeight
        )
    }

    private func viewRect(forDocumentRect rect: NSRect) -> NSRect {
        NSRect(x: rect.minX - visibleX, y: rect.minY, width: rect.width, height: rect.height)
    }

    private func channelRect(channel: Int, rowY: CGFloat, height: CGFloat) -> NSRect {
        NSRect(
            x: PatternGridMetrics.rowHeaderWidth + CGFloat(channel) * PatternGridMetrics.channelWidth,
            y: rowY,
            width: PatternGridMetrics.channelWidth,
            height: height
        )
    }

    private func visibleChannelRange(in rect: NSRect) -> Range<Int> {
        let first = max(0, Int(floor((rect.minX - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)))
        let last = min(channelCount - 1, Int(floor((rect.maxX - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)))
        guard first <= last else { return 0..<0 }
        return first..<(last + 1)
    }

    private var channelTintColor: NSColor {
        isDark
            ? NSColor.labelColor.withAlphaComponent(0.07)
            : NSColor.controlAccentColor.withAlphaComponent(0.07)
    }

    private var channelRuleColor: NSColor {
        isDark
            ? NSColor(calibratedWhite: 0.24, alpha: 0.72)
            : NSColor.separatorColor.withAlphaComponent(0.42)
    }

    private var activeHeaderBackgroundColor: NSColor {
        Design.Selection.nsElementBackground(isDark: isDark, alpha: isDark ? 0.26 : 0.54)
    }

    private var activeHeaderBorderColor: NSColor {
        Design.Selection.nsElementBorder(isDark: isDark, alpha: isDark ? 0.48 : 0.38)
    }

    private func channelHeaderAttributes(active: Bool) -> [NSAttributedString.Key: Any] {
        guard active else { return cachedHeaderAttributes }
        return [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .bold),
            .foregroundColor: Design.Selection.nsPrimaryText(isDark: isDark),
        ]
    }

    private func buttonBackgroundColor(active: Bool, kind: HeaderButtonKind) -> NSColor {
        guard active else {
            return isDark
                ? NSColor.controlBackgroundColor.withAlphaComponent(0.82)
                : NSColor.textBackgroundColor.withAlphaComponent(0.86)
        }
        switch kind {
            case .solo:
                return NSColor.controlAccentColor
            case .mute:
                return NSColor.systemRed.withAlphaComponent(isDark ? 0.72 : 0.84)
        }
    }

    private func buttonBorderColor(active: Bool, kind: HeaderButtonKind) -> NSColor {
        guard active else {
            return NSColor.separatorColor.withAlphaComponent(isDark ? 0.46 : 0.62)
        }
        switch kind {
            case .solo:
                return NSColor.controlAccentColor.highlight(withLevel: 0.22) ?? NSColor.controlAccentColor
            case .mute:
                return NSColor.systemRed
        }
    }

    private func fieldHeaderBackgroundColor(selected: Bool) -> NSColor {
        if selected {
            return isDark
                ? NSColor.controlAccentColor.withAlphaComponent(0.78)
                : Design.Selection.nsElementBackground(isDark: false)
        }
        return NSColor.textBackgroundColor.withAlphaComponent(isDark ? 0.34 : 0.72)
    }

    private func fieldHeaderBorderColor(selected: Bool) -> NSColor {
        selected
            ? Design.Selection.nsElementBorder(isDark: isDark, alpha: isDark ? 1 : 0.68)
            : NSColor.separatorColor.withAlphaComponent(isDark ? 0.34 : 0.54)
    }

    private func fieldHeaderSymbolColor(selected: Bool) -> NSColor {
        selected ? Design.Selection.nsPrimaryText(isDark: isDark) : .secondaryLabelColor
    }

    private func cachedFieldHeaderImage(symbolName: String, fallback: String, selected: Bool) -> NSImage? {
        let key = "\(symbolName)|\(selected)|\(isDark)"
        if let cached = cachedFieldSymbolImages[key] {
            return cached
        }
        guard let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: fallback) else {
            return nil
        }
        let symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(hierarchicalColor: fieldHeaderSymbolColor(selected: selected)))
        let configured = image.withSymbolConfiguration(symbolConfiguration) ?? image
        cachedFieldSymbolImages[key] = configured
        return configured
    }

    private var selectedFieldHeaderAttributes: [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 9, weight: .bold),
            .foregroundColor: fieldHeaderSymbolColor(selected: true),
        ]
    }

    private static func normalizedChannels(_ channels: Set<Int>, channelCount: Int) -> Set<Int> {
        channels.filter { (0..<max(1, channelCount)).contains($0) }
    }
}

private final class PatternGridToolTipOwner: NSObject {
    var texts: [NSView.ToolTipTag: String] = [:]

    @objc(view:stringForToolTip:point:userData:)
    func view(
        _ view: NSView,
        stringForToolTip tag: NSView.ToolTipTag,
        point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        texts[tag] ?? ""
    }
}

private enum PatternCompositionMenuAction: Int, CaseIterable {
    case crescendo
    case glideLegato
    case glideRetrigger
    case convertSelectionLegato
    case convertSelectionRetrigger
    case convertSelectionTie
    case majorArpeggio
    case minorArpeggio
    case suspendedSecondArpeggio
    case suspendedFourthArpeggio
    case diminishedArpeggio
    case augmentedArpeggio
    case gateAlternating
    case gateOffbeat
    case gateTresillo
    case gateSyncopated
    case customGate
    case customDelay
    case vibratoGentle
    case vibratoClassic
    case vibratoWide
    case customVibrato
    case tremoloGentle
    case tremoloClassic
    case tremoloWide
    case customTremolo
    case nativeNoteOff
    case nativeNoteOffWithDecrescendo

    var title: String {
        switch self {
            case .crescendo: "Crescendo"
            case .glideLegato: "Legato · no retrigger"
            case .glideRetrigger: "Retrigger on Arrival"
            case .convertSelectionLegato: "No Retrigger"
            case .convertSelectionRetrigger: "Retrigger Notes"
            case .convertSelectionTie: "Tie Notes · L00"
            case .majorArpeggio: "Major"
            case .minorArpeggio: "Minor"
            case .suspendedSecondArpeggio: "Suspended 2"
            case .suspendedFourthArpeggio: "Suspended 4"
            case .diminishedArpeggio: "Diminished"
            case .augmentedArpeggio: "Augmented"
            case .gateAlternating: "Alternating · 10"
            case .gateOffbeat: "Offbeat · 01"
            case .gateTresillo: "Tresillo · 10010010"
            case .gateSyncopated: "Syncopated · 10110100"
            case .customGate: "Custom…"
            case .customDelay: "Insert Delay…"
            case .vibratoGentle, .tremoloGentle: "Gentle · speed 2, depth 4"
            case .vibratoClassic, .tremoloClassic: "Classic · speed 3, depth 5"
            case .vibratoWide, .tremoloWide: "Wide · speed 4, depth 7"
            case .customVibrato, .customTremolo: "Custom…"
            case .nativeNoteOff: "Insert at Selection End"
            case .nativeNoteOffWithDecrescendo: "Decrescendo to Note Off"
        }
    }

    var recipe: PatternCompositionRecipe? {
        switch self {
            case .crescendo: .crescendo
            case .glideLegato: .glideToNextNote(arrival: .legato)
            case .glideRetrigger: .glideToNextNote(arrival: .retrigger)
            case .convertSelectionLegato: .convertSelectionToLegato(arrival: .legato)
            case .convertSelectionRetrigger: .convertSelectionToLegato(arrival: .retrigger)
            case .convertSelectionTie: .convertSelectionToLegato(arrival: .tie)
            case .majorArpeggio: .arpeggioToNextNote(.major)
            case .minorArpeggio: .arpeggioToNextNote(.minor)
            case .suspendedSecondArpeggio: .arpeggioToNextNote(.suspendedSecond)
            case .suspendedFourthArpeggio: .arpeggioToNextNote(.suspendedFourth)
            case .diminishedArpeggio: .arpeggioToNextNote(.diminished)
            case .augmentedArpeggio: .arpeggioToNextNote(.augmented)
            case .gateAlternating: .rhythmicGate(PatternGatePattern(steps: [true, false]))
            case .gateOffbeat: .rhythmicGate(PatternGatePattern(steps: [false, true]))
            case .gateTresillo: .rhythmicGate(PatternGatePattern(
                steps: [true, false, false, true, false, false, true, false]
            ))
            case .gateSyncopated: .rhythmicGate(PatternGatePattern(
                steps: [true, false, true, true, false, true, false, false]
            ))
            case .vibratoGentle: .vibratoToNextNote(parameter: 0x24)
            case .vibratoClassic: .vibratoToNextNote(parameter: 0x35)
            case .vibratoWide: .vibratoToNextNote(parameter: 0x47)
            case .tremoloGentle: .tremoloToNextNote(parameter: 0x24)
            case .tremoloClassic: .tremoloToNextNote(parameter: 0x35)
            case .tremoloWide: .tremoloToNextNote(parameter: 0x47)
            case .nativeNoteOff: .nativeNoteOff(decrescendo: false)
            case .nativeNoteOffWithDecrescendo: .nativeNoteOff(decrescendo: true)
            case .customGate, .customDelay, .customVibrato, .customTremolo: nil
        }
    }

    var customModulationKind: PatternModulationKind? {
        switch self {
            case .customVibrato: .vibrato
            case .customTremolo: .tremolo
            default: nil
        }
    }

    var opensGateEditor: Bool {
        self == .customGate
    }

    var opensDelayEditor: Bool {
        self == .customDelay
    }
}

private final class PatternGridDocumentView: NSView {
    fileprivate weak var coordinator: PatternGridCanvas.Coordinator?

    private var rows: [PatternRow] = []
    private var ghostFlags: [PatternGhostFlag] = []
    private var waveformLanes = PatternWaveformLaneSnapshot.empty
    private var channelCount = 0
    private var cursor = TrackerCursor()
    private var selectedPatternColumn: PatternColumnSelection?
    private var selectedPatternEvents: PatternEventSelection?
    private var isPlaying = false
    private var isDark = false
    private var channelSeparationStyle = PatternChannelSeparationStyle.verticalRules
    private var waveformLaneDisplayMode = PatternWaveformLaneDisplayMode.energy
    private var dragSelectionStart: (row: Int, channel: Int, allChannels: Bool, originY: CGFloat)?
    private var dragSelectionEngaged = false
    private var cellMoveStart: (row: Int, channel: Int)?
    private var cellMoveTarget: (row: Int, channel: Int)?
    private var contextMenuCell: (row: Int, channel: Int)?

    private let cachedHeaderAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]
    private let cachedRowHeaderAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]
    private let cachedCellAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
        .foregroundColor: NSColor.labelColor,
    ]
    private lazy var cachedCellTextHeight: CGFloat = ("0" as NSString).size(withAttributes: cachedCellAttributes).height
    private lazy var cachedRowHeaderTextHeight: CGFloat = ("00" as NSString).size(withAttributes: cachedRowHeaderAttributes).height

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        rows: [PatternRow],
        ghostFlags: [PatternGhostFlag],
        waveformLanes: PatternWaveformLaneSnapshot,
        channelCount: Int,
        cursor: TrackerCursor,
        selectedPatternColumn: PatternColumnSelection?,
        selectedPatternEvents: PatternEventSelection?,
        isPlaying: Bool,
        isDark: Bool,
        channelSeparationStyle: PatternChannelSeparationStyle,
        waveformLaneDisplayMode: PatternWaveformLaneDisplayMode
    ) {
        PaulinchePerformanceDiagnostics.measure("PatternGridDocumentView.update") {
        let oldSize = frame.size
        let oldRows = self.rows
        let oldGhostFlags = self.ghostFlags
        let oldWaveformLanes = self.waveformLanes
        let oldChannelCount = self.channelCount
        let oldCursor = self.cursor
        let oldSelectedPatternColumn = self.selectedPatternColumn
        let oldSelectedPatternEvents = self.selectedPatternEvents
        let oldIsPlaying = self.isPlaying
        let oldIsDark = self.isDark
        let oldChannelSeparationStyle = self.channelSeparationStyle
        let oldWaveformLaneDisplayMode = self.waveformLaneDisplayMode
        let normalizedChannelCount = max(1, channelCount)

        self.rows = rows
        self.ghostFlags = ghostFlags.allSatisfy({ $0.channel >= 0 && $0.channel < normalizedChannelCount })
            ? ghostFlags
            : ghostFlags.filter { $0.channel >= 0 && $0.channel < normalizedChannelCount }
        self.waveformLanes = waveformLanes.channelCount == normalizedChannelCount
            ? waveformLanes
            : .empty
        self.channelCount = normalizedChannelCount
        self.cursor = cursor
        self.selectedPatternColumn = selectedPatternColumn.map {
            PatternColumnSelection(channel: min(normalizedChannelCount - 1, max(0, $0.channel)), field: $0.field)
        }
        self.selectedPatternEvents = selectedPatternEvents?.normalized(rowCount: rows.count, channelCount: normalizedChannelCount)
        self.isPlaying = isPlaying
        self.isDark = isDark
        self.channelSeparationStyle = channelSeparationStyle
        self.waveformLaneDisplayMode = waveformLaneDisplayMode

        let newSize = NSSize(
            width: PatternGridMetrics.rowHeaderWidth + CGFloat(self.channelCount) * PatternGridMetrics.channelWidth,
            height: CGFloat(rows.count) * PatternGridMetrics.rowHeight
        )
        if oldSize != newSize {
            setFrameSize(newSize)
        }

        if oldSize != newSize || oldRows != rows || oldGhostFlags != self.ghostFlags || oldWaveformLanes != self.waveformLanes || oldChannelCount != normalizedChannelCount || oldIsDark != isDark || oldChannelSeparationStyle != channelSeparationStyle || oldWaveformLaneDisplayMode != waveformLaneDisplayMode {
            needsDisplay = true
        } else if oldSelectedPatternColumn != self.selectedPatternColumn || oldSelectedPatternEvents != self.selectedPatternEvents {
            needsDisplay = true
        } else if oldCursor != cursor || oldIsPlaying != isPlaying {
            invalidateRow(oldCursor.row)
            invalidateRow(cursor.row)
        }
        }
    }

    func scrollCursorIfNeeded(in scrollView: NSScrollView, previousCursor: TrackerCursor?) {
        PaulinchePerformanceDiagnostics.measure("PatternGridDocumentView.scrollCursor") {
        guard rows.indices.contains(cursor.row) else { return }

        let rowTop = CGFloat(cursor.row) * PatternGridMetrics.rowHeight
        let rowRect = NSRect(x: 0, y: rowTop, width: bounds.width, height: PatternGridMetrics.rowHeight)
        let visibleRect = scrollView.contentView.bounds
        guard visibleRect.height > 0 else { return }

        if previousCursor == nil, cursor.row == 0 {
            scrollVertically(in: scrollView, visibleRect: visibleRect, to: 0)
            return
        }

        let rowChanged = previousCursor?.row != cursor.row
        let orderChanged = previousCursor?.order != cursor.order
        let cursorIsFullyVisible = visibleRect.contains(rowRect)
        guard rowChanged || orderChanged || !cursorIsFullyVisible else { return }
        guard !cursorIsFullyVisible else { return }

        let scrollY = scrollOrigin(for: rowRect, visibleRect: visibleRect)
        scrollVertically(in: scrollView, visibleRect: visibleRect, to: scrollY)
        }
    }

    private func scrollOrigin(for rowRect: NSRect, visibleRect: NSRect) -> CGFloat {
        let maxY = max(0, bounds.height - visibleRect.height)
        if rowRect.minY < visibleRect.minY {
            return min(max(0, rowRect.minY), maxY)
        }
        if rowRect.maxY > visibleRect.maxY {
            return min(max(0, rowRect.maxY - visibleRect.height), maxY)
        }
        return visibleRect.origin.y
    }

    private func scrollVertically(in scrollView: NSScrollView, visibleRect: NSRect, to y: CGFloat) {
        guard abs(visibleRect.origin.y - y) >= 0.5 else { return }
        scrollView.contentView.scroll(to: NSPoint(x: visibleRect.origin.x, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        // Clicking the row number (the label gutter, left of the channels) previews
        // the whole row rather than being snapped onto channel 1.
        if point.x < PatternGridMetrics.rowHeaderLabelWidth {
            guard rows.indices.contains(row) else { return }
            coordinator?.selectRow(row)
            return
        }
        let channel = channel(at: point)
        guard rows.indices.contains(row), channel >= 0, channel < channelCount else { return }
        let rowY = CGFloat(row) * PatternGridMetrics.rowHeight
        let channelRect = channelRect(channel: channel, rowY: rowY, height: PatternGridMetrics.rowHeight)
        let field = PatternGridMetrics.field(
            at: point,
            in: channelRect,
            rowY: rowY + 3,
            height: PatternGridMetrics.rowHeight - 6
        )
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let semanticFlags = flags.subtracting([.numericPad, .function])
        let extendingRange = flags.contains(.shift)
        let allChannels = flags.contains(.option)
        let startsCellMove = semanticFlags == [.command] && !rows[row].cells[channel].isEmpty
        coordinator?.selectCell(row, channel, field, extendingRange, allChannels)
        if event.clickCount >= 2, !extendingRange, !flags.contains(.command) {
            coordinator?.openInstrumentEditorForCell(row, channel)
        }
        cellMoveStart = startsCellMove ? (row, channel) : nil
        cellMoveTarget = nil
        dragSelectionStart = extendingRange || flags.contains(.command) ? nil : (row, channel, allChannels, point.y)
        dragSelectionEngaged = false
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        let channel = channel(at: point)
        guard rows.indices.contains(row), channel >= 0, channel < channelCount else { return }

        let rowY = CGFloat(row) * PatternGridMetrics.rowHeight
        let channelRect = channelRect(channel: channel, rowY: rowY, height: PatternGridMetrics.rowHeight)
        let field = PatternGridMetrics.field(
            at: point,
            in: channelRect,
            rowY: rowY + 3,
            height: PatternGridMetrics.rowHeight - 6
        )
        guard field == .note else { return }

        let isInsideSelection = selectedPatternEvents?.contains(
            row: row,
            channel: channel,
            rowCount: rows.count,
            channelCount: channelCount
        ) ?? false
        if !isInsideSelection {
            coordinator?.selectCell(row, channel, field, false, false)
        }
        contextMenuCell = (row, channel)
        NSMenu.popUpContextMenu(
            compositionMenu(
                hasSourceNote: rows[row].cells[channel].note != nil,
                canGateHeldNote: canGateHeldNote(at: row, channel: channel)
            ),
            with: event,
            for: self
        )
    }

    private func compositionMenu(hasSourceNote: Bool, canGateHeldNote: Bool) -> NSMenu {
        let menu = NSMenu(title: "Composition Tools")
        let continueItem = NSMenuItem(
            title: "Continue",
            action: #selector(continuePatternFromContextMenu(_:)),
            keyEquivalent: ""
        )
        continueItem.target = self
        menu.addItem(continueItem)
        if hasMultiRowSelectionAtContextCell {
            menu.addItem(compositionSubmenuItem(
                title: "Paulinche Note Off",
                actions: [.nativeNoteOff, .nativeNoteOffWithDecrescendo]
            ))
        } else {
            let noteOffItem = compositionMenuItem(for: .nativeNoteOff)
            noteOffItem.title = "Paulinche Note Off"
            menu.addItem(noteOffItem)
        }
        menu.addItem(.separator())

        let crescendoItem = compositionMenuItem(for: .crescendo)
        crescendoItem.isEnabled = hasMultiRowSelectionAtContextCell || !hasSourceNote
        menu.addItem(crescendoItem)

        menu.addItem(compositionSubmenuItem(
            title: "Glide to Next Note",
            actions: [.glideLegato, .glideRetrigger]
        ))
        let convertSelectionItem = compositionSubmenuItem(
            title: "Convert Selection to Legato",
            actions: [.convertSelectionLegato, .convertSelectionRetrigger, .convertSelectionTie]
        )
        convertSelectionItem.isEnabled = canConvertSelectionToLegato
        menu.addItem(convertSelectionItem)

        guard hasSourceNote else {
            if canGateHeldNote {
                menu.addItem(.separator())
                menu.addItem(rhythmicGateMenuItem())
            }
            menu.addItem(.separator())
            let item = NSMenuItem(
                title: "Arpeggio and Modulation Require a Source Note",
                action: nil,
                keyEquivalent: ""
            )
            item.isEnabled = false
            menu.addItem(item)
            return menu
        }

        menu.addItem(.separator())

        menu.addItem(compositionMenuItem(for: .customDelay))

        let arpeggioItem = NSMenuItem(title: "Arpeggio", action: nil, keyEquivalent: "")
        let arpeggioMenu = NSMenu(title: "Arpeggio")
        for action in [
            PatternCompositionMenuAction.majorArpeggio,
            .minorArpeggio,
            .suspendedSecondArpeggio,
            .suspendedFourthArpeggio,
            .diminishedArpeggio,
            .augmentedArpeggio,
        ] {
            arpeggioMenu.addItem(compositionMenuItem(for: action))
        }
        arpeggioItem.submenu = arpeggioMenu
        menu.addItem(arpeggioItem)

        menu.addItem(rhythmicGateMenuItem())

        menu.addItem(compositionSubmenuItem(
            title: "Vibrato to Next Note",
            actions: [.vibratoGentle, .vibratoClassic, .vibratoWide, .customVibrato],
            separatorBeforeLastAction: true
        ))
        menu.addItem(compositionSubmenuItem(
            title: "Tremolo to Next Note",
            actions: [.tremoloGentle, .tremoloClassic, .tremoloWide, .customTremolo],
            separatorBeforeLastAction: true
        ))
        return menu
    }

    private func rhythmicGateMenuItem() -> NSMenuItem {
        compositionSubmenuItem(
            title: "Rhythmic Gate",
            actions: [.gateAlternating, .gateOffbeat, .gateTresillo, .gateSyncopated, .customGate],
            separatorBeforeLastAction: true
        )
    }

    private var hasMultiRowSelectionAtContextCell: Bool {
        guard let contextMenuCell,
              let selection = selectedPatternEvents?.normalized(
                rowCount: rows.count,
                channelCount: channelCount
              ),
              selection.contains(
                row: contextMenuCell.row,
                channel: contextMenuCell.channel,
                rowCount: rows.count,
                channelCount: channelCount
              ),
              let selectedRows = selection.rowRange(rowCount: rows.count)
        else { return false }
        return selectedRows.count > 1
    }

    private var canConvertSelectionToLegato: Bool {
        guard let contextMenuCell,
              let selection = selectedPatternEvents?.normalized(
                  rowCount: rows.count,
                  channelCount: channelCount
              ),
              selection.contains(
                  row: contextMenuCell.row,
                  channel: contextMenuCell.channel,
                  rowCount: rows.count,
                  channelCount: channelCount
              ),
              let selectedRows = selection.rowRange(rowCount: rows.count)
        else { return false }

        return selection.channelScope.channelRange(channelCount: channelCount).contains { channel in
            selectedRows.lazy.filter { row in
                self.rows[row].cells[channel].note != nil
            }.prefix(2).count == 2
        }
    }

    private func canGateHeldNote(at row: Int, channel: Int) -> Bool {
        guard let selection = selectedPatternEvents?.normalized(
            rowCount: rows.count,
            channelCount: channelCount
        ),
              selection.contains(
                row: row,
                channel: channel,
                rowCount: rows.count,
                channelCount: channelCount
              ),
              let selectedRows = selection.rowRange(rowCount: rows.count),
              !selectedRows.isEmpty,
              rows.indices.contains(selectedRows.lowerBound),
              rows[selectedRows.lowerBound].cells.indices.contains(channel)
        else { return false }

        if rows[selectedRows.lowerBound].cells[channel].note != nil {
            return true
        }
        guard selectedRows.lowerBound > 0 else { return false }
        return stride(from: selectedRows.lowerBound - 1, through: 0, by: -1).contains { candidate in
            rows[candidate].cells[channel].note != nil
        }
    }

    @objc private func continuePatternFromContextMenu(_ sender: NSMenuItem) {
        guard let contextMenuCell else { return }
        coordinator?.continuePattern(contextMenuCell.row, contextMenuCell.channel)
    }

    private func compositionSubmenuItem(
        title: String,
        actions: [PatternCompositionMenuAction],
        separatorBeforeLastAction: Bool = false
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: title)
        for (index, action) in actions.enumerated() {
            if separatorBeforeLastAction, index == actions.count - 1 {
                submenu.addItem(.separator())
            }
            submenu.addItem(compositionMenuItem(for: action))
        }
        item.submenu = submenu
        return item
    }

    private func compositionMenuItem(for action: PatternCompositionMenuAction) -> NSMenuItem {
        let item = NSMenuItem(
            title: action.title,
            action: #selector(applyCompositionMenuAction(_:)),
            keyEquivalent: ""
        )
        item.target = self
        item.tag = action.rawValue
        return item
    }

    @objc private func applyCompositionMenuAction(_ sender: NSMenuItem) {
        guard let action = PatternCompositionMenuAction(rawValue: sender.tag),
              let contextMenuCell
        else { return }
        if let recipe = action.recipe {
            coordinator?.applyCompositionRecipe(recipe, contextMenuCell.row, contextMenuCell.channel)
        } else if action.opensGateEditor {
            coordinator?.presentGateEditor(contextMenuCell.row, contextMenuCell.channel)
        } else if action.opensDelayEditor {
            coordinator?.presentDelayEditor(contextMenuCell.row, contextMenuCell.channel)
        } else if let kind = action.customModulationKind {
            coordinator?.presentModulationEditor(kind, contextMenuCell.row, contextMenuCell.channel)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let start = cellMoveStart {
            let target = (
                row: min(max(0, row(at: point)), rows.count - 1),
                channel: min(max(0, channel(at: point)), channelCount - 1)
            )
            let newTarget = target.row == start.row && target.channel == start.channel ? nil : target
            updateCellMoveTarget(newTarget)
            if newTarget != nil {
                NSCursor.closedHand.set()
            }
            return
        }

        guard !rows.isEmpty, let start = dragSelectionStart else { return }
        let deltaY = point.y - start.originY
        let targetChannel = min(max(0, channel(at: point)), channelCount - 1)
        let crossedChannelBoundary = targetChannel != start.channel
        // Keep small pointer jitter as a click, but engage immediately after crossing
        // either a row or channel boundary so the drag always describes a rectangle.
        guard dragSelectionEngaged
            || abs(deltaY) >= PatternGridMetrics.rowHeight
            || crossedChannelBoundary
        else { return }
        dragSelectionEngaged = true
        let targetRow: Int
        if abs(deltaY) >= PatternGridMetrics.rowHeight {
            // Consume the activation row so vertical dragging retains the established
            // one-row-per-step feel while horizontal-only dragging stays on the anchor.
            let direction: CGFloat = deltaY >= 0 ? 1 : -1
            let adjustedRow = row(at: NSPoint(x: point.x, y: point.y - direction * PatternGridMetrics.rowHeight))
            targetRow = min(max(0, adjustedRow), rows.count - 1)
        } else {
            targetRow = start.row
        }
        let allChannels = start.allChannels || event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.option)
        coordinator?.selectEventRange(start.row, targetRow, start.channel, targetChannel, allChannels)
        window?.invalidateCursorRects(for: self)
    }

    override func mouseUp(with event: NSEvent) {
        if let source = cellMoveStart, let destination = cellMoveTarget {
            coordinator?.movePatternCell(source.row, source.channel, destination.row, destination.channel)
        }
        updateCellMoveTarget(nil)
        cellMoveStart = nil
        dragSelectionStart = nil
        dragSelectionEngaged = false
        NSCursor.arrow.set()
    }

    private func updateCellMoveTarget(_ target: (row: Int, channel: Int)?) {
        let oldTarget = cellMoveTarget
        guard oldTarget?.row != target?.row || oldTarget?.channel != target?.channel else { return }
        cellMoveTarget = target
        if let oldTarget {
            invalidateRow(oldTarget.row)
        }
        if let target {
            invalidateRow(target.row)
        }
    }

    private func row(at point: NSPoint) -> Int {
        Int(point.y / PatternGridMetrics.rowHeight)
    }

    private func channel(at point: NSPoint) -> Int {
        Int((point.x - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)
    }

    override func draw(_ dirtyRect: NSRect) {
        PaulinchePerformanceDiagnostics.measureAndReport("PatternGridDocumentView.draw", thresholdMs: 8, context: "h\(Int(dirtyRect.height))") {
            NSColor.textBackgroundColor.setFill()
            dirtyRect.fill()

            drawChannelRules(dirtyRect)
            drawChannelBackgrounds(dirtyRect)
            drawWaveformLanes(dirtyRect)
            drawGhostFlags(dirtyRect)
            drawRows(dirtyRect)
        }
    }

    private func drawChannelBackgrounds(_ dirtyRect: NSRect) {
        guard channelSeparationStyle == .alternatingBackgrounds else { return }
        let height = max(bounds.height, dirtyRect.height)
        for channel in visibleChannelRange(in: dirtyRect) where channel.isMultiple(of: 2) == false {
            channelTintColor.setFill()
            channelRect(channel: channel, rowY: dirtyRect.minY, height: height).intersection(dirtyRect).fill()
        }
    }

    private func drawChannelRules(_ dirtyRect: NSRect) {
        guard channelSeparationStyle == .verticalRules else { return }
        channelRuleColor.setFill()
        for channel in visibleChannelRange(in: dirtyRect) where channel > 0 {
            let x = PatternGridMetrics.rowHeaderWidth + CGFloat(channel) * PatternGridMetrics.channelWidth
            NSRect(x: x, y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()
        }
    }

    private func drawGhostFlags(_ dirtyRect: NSRect) {
        guard !ghostFlags.isEmpty, !rows.isEmpty else { return }
        let visibleChannels = visibleChannelRange(in: dirtyRect)
        for flag in ghostFlags where visibleChannels.contains(flag.channel) {
            let startY = CGFloat(max(0, Double(flag.startRow))) * PatternGridMetrics.rowHeight
            let endY = CGFloat(min(Double(rows.count), max(Double(flag.startRow), flag.endRow))) * PatternGridMetrics.rowHeight
            let channelRect = channelRect(channel: flag.channel, rowY: startY, height: max(1, endY - startY))
            let bodyRect = ghostFlagBodyRect(in: channelRect)
            let markerRect = ghostFlagMarkerRect(channelRect: channelRect)
            guard bodyRect.intersects(dirtyRect) || markerRect.intersects(dirtyRect) else { continue }

            let isLooped = flag.endReason == .loopContinuesPastPattern
            if bodyRect.intersects(dirtyRect) {
                let path = NSBezierPath(roundedRect: bodyRect, xRadius: 2.5, yRadius: 2.5)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: dirtyRect).setClip()
                Design.PatternGhostFlag.body(isDark: isDark, looped: isLooped).setFill()
                path.fill()

                Design.PatternGhostFlag.edge(isDark: isDark, looped: isLooped).setStroke()
                path.lineWidth = isLooped ? 1.0 : 0.8
                if isLooped {
                    path.setLineDash([3, 3], count: 2, phase: 0)
                }
                path.stroke()
                NSGraphicsContext.restoreGraphicsState()
            }

            drawGhostFlagEndMarker(flag, channelRect: channelRect, dirtyRect: dirtyRect)
        }
    }

    private func drawWaveformLanes(_ dirtyRect: NSRect) {
        guard waveformLanes.rowCount == rows.count,
              waveformLanes.channelCount == channelCount,
              waveformLanes.bucketsPerRow > 0,
              !rows.isEmpty
        else { return }

        let firstRow = max(0, Int(floor(dirtyRect.minY / PatternGridMetrics.rowHeight)))
        let lastRow = min(rows.count - 1, Int(ceil(dirtyRect.maxY / PatternGridMetrics.rowHeight)))
        guard firstRow <= lastRow else { return }

        if dirtyRect.minX < PatternGridMetrics.rowHeaderWidth {
            drawMixWaveformLane(firstRow: firstRow, lastRow: lastRow, dirtyRect: dirtyRect)
        }

        let visibleChannels = visibleChannelRange(in: dirtyRect)
        for channel in visibleChannels {
            drawChannelWaveformLane(
                channel: channel,
                firstRow: firstRow,
                lastRow: lastRow,
                dirtyRect: dirtyRect
            )
        }
    }

    private func drawMixWaveformLane(firstRow: Int, lastRow: Int, dirtyRect: NSRect) {
        let laneRect = PatternGridMetrics.mixLaneRect(
            y: CGFloat(firstRow) * PatternGridMetrics.rowHeight,
            height: CGFloat(lastRow - firstRow + 1) * PatternGridMetrics.rowHeight
        )
        guard laneRect.intersects(dirtyRect) else { return }
        drawWaveformGuide(in: laneRect, dirtyRect: dirtyRect)
        drawWaveformBuckets(
            laneRect: laneRect,
            firstRow: firstRow,
            lastRow: lastRow,
            color: { Design.PatternWaveformLane.mix(isDark: isDark, level: $0) },
            dirtyRect: dirtyRect
        ) { row, bucket in
            waveformLanes.mixLaneBucket(row: row, bucket: bucket)
        }
    }

    private func drawChannelWaveformLane(channel: Int, firstRow: Int, lastRow: Int, dirtyRect: NSRect) {
        let channelRect = channelRect(
            channel: channel,
            rowY: CGFloat(firstRow) * PatternGridMetrics.rowHeight,
            height: CGFloat(lastRow - firstRow + 1) * PatternGridMetrics.rowHeight
        )
        let laneRect = PatternGridMetrics.waveformLaneRect(
            in: channelRect,
            y: channelRect.minY,
            height: channelRect.height
        )
        guard laneRect.intersects(dirtyRect) else { return }
        drawWaveformGuide(in: laneRect, dirtyRect: dirtyRect)
        drawWaveformBuckets(
            laneRect: laneRect,
            firstRow: firstRow,
            lastRow: lastRow,
            color: { Design.PatternWaveformLane.channel(isDark: isDark, level: $0) },
            dirtyRect: dirtyRect
        ) { row, bucket in
            waveformLanes.laneBucket(channel: channel, row: row, bucket: bucket)
        }
    }

    private func drawWaveformGuide(in laneRect: NSRect, dirtyRect: NSRect) {
        Design.PatternWaveformLane.guide(isDark: isDark).setFill()
        let centerX = laneRect.midX - 0.5
        NSRect(x: centerX, y: laneRect.minY, width: 1, height: laneRect.height).intersection(dirtyRect).fill()
    }

    private func drawWaveformBuckets(
        laneRect: NSRect,
        firstRow: Int,
        lastRow: Int,
        color: (Double) -> NSColor,
        dirtyRect: NSRect,
        bucket: (Int, Int) -> PatternWaveformLaneBucket
    ) {
        if waveformLaneDisplayMode == .waveform {
            drawConnectedWaveform(
                laneRect: laneRect,
                firstRow: firstRow,
                lastRow: lastRow,
                color: color,
                dirtyRect: dirtyRect,
                bucket: bucket
            )
            return
        }

        let bucketHeight = PatternGridMetrics.rowHeight / CGFloat(waveformLanes.bucketsPerRow)
        for row in firstRow...lastRow {
            for bucketIndex in 0..<waveformLanes.bucketsPerRow {
                let value = bucket(row, bucketIndex)
                guard value.peak > 0.015 else { continue }
                let y = CGFloat(row) * PatternGridMetrics.rowHeight + CGFloat(bucketIndex) * bucketHeight
                let rect = energyBucketRect(
                    value: value,
                    laneRect: laneRect,
                    y: y,
                    bucketHeight: bucketHeight
                )
                color(value.peak).setFill()
                rect.intersection(dirtyRect).fill()
            }
        }
    }

    private func drawConnectedWaveform(
        laneRect: NSRect,
        firstRow: Int,
        lastRow: Int,
        color: (Double) -> NSColor,
        dirtyRect: NSRect,
        bucket: (Int, Int) -> PatternWaveformLaneBucket
    ) {
        let bucketHeight = PatternGridMetrics.rowHeight / CGFloat(waveformLanes.bucketsPerRow)
        var upperPoints: [NSPoint] = []
        var lowerPoints: [NSPoint] = []
        var maxPeak = 0.0

        func flushPath() {
            if upperPoints.count == 1, lowerPoints.count == 1 {
                color(maxPeak).setFill()
                let minX = min(upperPoints[0].x, lowerPoints[0].x)
                let maxX = max(upperPoints[0].x, lowerPoints[0].x)
                NSRect(
                    x: minX,
                    y: upperPoints[0].y - 0.5,
                    width: max(1, maxX - minX),
                    height: 1
                ).fill()
                upperPoints.removeAll(keepingCapacity: true)
                lowerPoints.removeAll(keepingCapacity: true)
                maxPeak = 0
                return
            }

            guard upperPoints.count > 1, lowerPoints.count == upperPoints.count else {
                upperPoints.removeAll(keepingCapacity: true)
                lowerPoints.removeAll(keepingCapacity: true)
                maxPeak = 0
                return
            }

            let path = NSBezierPath()
            path.move(to: upperPoints[0])
            for point in upperPoints.dropFirst() {
                path.line(to: point)
            }
            for point in lowerPoints.reversed() {
                path.line(to: point)
            }
            path.close()

            color(maxPeak).setFill()
            path.fill()

            color(min(1, maxPeak + 0.18)).setStroke()
            path.lineWidth = 0.8
            path.stroke()

            upperPoints.removeAll(keepingCapacity: true)
            lowerPoints.removeAll(keepingCapacity: true)
            maxPeak = 0
        }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: dirtyRect).setClip()
        for row in firstRow...lastRow {
            for bucketIndex in 0..<waveformLanes.bucketsPerRow {
                let value = bucket(row, bucketIndex)
                guard value.peak > 0.015 else {
                    flushPath()
                    continue
                }

                let y = CGFloat(row) * PatternGridMetrics.rowHeight
                    + CGFloat(bucketIndex) * bucketHeight
                    + bucketHeight * 0.5
                let points = waveformEnvelopePoints(value: value, laneRect: laneRect, y: y)
                upperPoints.append(points.upper)
                lowerPoints.append(points.lower)
                maxPeak = max(maxPeak, value.peak)
            }
        }
        flushPath()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func energyBucketRect(
        value: PatternWaveformLaneBucket,
        laneRect: NSRect,
        y: CGFloat,
        bucketHeight: CGFloat
    ) -> NSRect {
        let width = max(1, laneRect.width * CGFloat(value.peak))
        return NSRect(
            x: laneRect.midX - width * 0.5,
            y: y + 0.5,
            width: width,
            height: max(1, bucketHeight - 1)
        )
    }

    private func waveformEnvelopePoints(
        value: PatternWaveformLaneBucket,
        laneRect: NSRect,
        y: CGFloat
    ) -> (upper: NSPoint, lower: NSPoint) {
        let halfWidth = laneRect.width * 0.5
        let gain = 2.2
        let minLevel = max(-1, min(1, value.minLevel * gain))
        let maxLevel = max(-1, min(1, value.maxLevel * gain))
        var minX = laneRect.midX + CGFloat(minLevel) * halfWidth
        var maxX = laneRect.midX + CGFloat(maxLevel) * halfWidth
        if abs(maxX - minX) < 2.5 {
            let sampleLevel = max(-1, min(1, value.sampleLevel * gain))
            let sampleX = laneRect.midX + CGFloat(sampleLevel) * halfWidth
            minX = min(laneRect.midX, sampleX) - 1
            maxX = max(laneRect.midX, sampleX) + 1
        }
        return (upper: NSPoint(x: maxX, y: y), lower: NSPoint(x: minX, y: y))
    }

    private func ghostFlagBodyRect(in channelRect: NSRect) -> NSRect {
        let width: CGFloat = 4
        let noteMaxX = PatternGridMetrics.fieldStartX(in: channelRect)
            + PatternGridMetrics.width(for: .note)
        let gapX = noteMaxX + ((PatternGridMetrics.fieldSpacing - width) * 0.5) - 8
        return NSRect(
            x: gapX,
            y: channelRect.minY,
            width: width,
            height: max(1, channelRect.height)
        )
    }

    private func drawGhostFlagEndMarker(_ flag: PatternGhostFlag, channelRect: NSRect, dirtyRect: NSRect) {
        let markerRect = ghostFlagMarkerRect(channelRect: channelRect)
        guard markerRect.intersects(dirtyRect) else { return }

        switch flag.endReason {
            case .naturalEnd:
                break
            case .cutByNote:
                Design.PatternGhostFlag.cut(isDark: isDark).setFill()
                markerRect.insetBy(dx: -2, dy: 0).intersection(dirtyRect).fill()
            case .continuesPastPattern:
                drawContinuationChevron(in: markerRect, looped: false)
            case .loopContinuesPastPattern:
                drawContinuationChevron(in: markerRect, looped: true)
            case .unknown:
                Design.PatternGhostFlag.edge(isDark: isDark, looped: false).setFill()
                markerRect.intersection(dirtyRect).fill()
        }
    }

    private func ghostFlagMarkerRect(channelRect: NSRect) -> NSRect {
        let laneRect = ghostFlagBodyRect(in: channelRect)
        let width: CGFloat = 8
        let x = laneRect.midX - (width * 0.5)
        let y = min(channelRect.maxY - 2, CGFloat(rows.count) * PatternGridMetrics.rowHeight - 2)
        return NSRect(x: x, y: y, width: width, height: 2)
    }

    private func drawContinuationChevron(in rect: NSRect, looped: Bool) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX, y: rect.minY))
        path.line(to: NSPoint(x: rect.midX, y: rect.maxY + 3))
        path.line(to: NSPoint(x: rect.maxX, y: rect.minY))
        Design.PatternGhostFlag.edge(isDark: isDark, looped: looped).setStroke()
        path.lineWidth = 1.2
        path.stroke()
    }

    private func drawRows(_ dirtyRect: NSRect) {
        guard !rows.isEmpty else { return }

        let firstRow = max(0, Int(floor(dirtyRect.minY / PatternGridMetrics.rowHeight)))
        let lastRow = min(rows.count - 1, Int(ceil(dirtyRect.maxY / PatternGridMetrics.rowHeight)))
        guard firstRow <= lastRow else { return }

        for rowIndex in firstRow...lastRow {
            drawRow(rowIndex, dirtyRect: dirtyRect)
        }
    }

    private func drawRow(_ rowIndex: Int, dirtyRect: NSRect) {
        let y = CGFloat(rowIndex) * PatternGridMetrics.rowHeight
        let rowRect = NSRect(x: 0, y: y, width: bounds.width, height: PatternGridMetrics.rowHeight)
        if cursor.row == rowIndex {
            cursorRowColor.setFill()
            dirtyRect.intersection(rowRect).fill()
        }

        if dirtyRect.minX < PatternGridMetrics.rowHeaderWidth {
            drawRowHeader(rowIndex, y: y)
        }

        let row = rows[rowIndex]
        for channel in visibleChannelRange(in: dirtyRect).filter({ $0 < row.cells.count }) {
            drawCell(row.cells[channel], rowIndex: rowIndex, channel: channel)
        }
    }

    private func drawCell(_ cell: PatternCell, rowIndex: Int, channel: Int) {
        let y = CGFloat(rowIndex) * PatternGridMetrics.rowHeight
        let rect = channelRect(channel: channel, rowY: y, height: PatternGridMetrics.rowHeight)
        let isSelectedChannel = cursor.row == rowIndex && cursor.channel == channel
        let isSelectedEvent = selectedPatternEvents?.contains(
            row: rowIndex,
            channel: channel,
            rowCount: rows.count,
            channelCount: channelCount
        ) ?? false

        if isSelectedEvent {
            eventSelectionColor.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), xRadius: 3, yRadius: 3).fill()
        }

        if isSelectedChannel {
            channelSelectionColor.setFill()
            rect.insetBy(dx: 2, dy: 2).fill()
        }

        if cellMoveTarget?.row == rowIndex, cellMoveTarget?.channel == channel {
            let targetPath = NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), xRadius: 3, yRadius: 3)
            NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.24 : 0.16).setFill()
            targetPath.fill()
            NSColor.controlAccentColor.setStroke()
            targetPath.lineWidth = 2
            targetPath.stroke()
        }

        for item in PatternGridMetrics.fieldRects(in: rect, rowY: y + 3, height: PatternGridMetrics.rowHeight - 6) {
            drawField(
                fieldValue(for: item.field, in: cell),
                field: item.field,
                rect: item.rect,
                selectedCell: isSelectedChannel,
                selectedColumn: selectedPatternColumn == PatternColumnSelection(channel: channel, field: item.field)
            )
        }
    }

    private func fieldValue(for field: TrackerField, in cell: PatternCell) -> String {
        switch field {
            case .note:
                return cell.note?.trackerName ?? "---"
            case .instrument:
                return cell.instrument.map { String(format: "%02d", $0 + 1) } ?? "--"
            case .volume:
                return cell.volume.map { String(format: "%02d", $0) } ?? "--"
            case .effectCommand:
                return cell.effect?.code ?? "-"
            case .effectArgument:
                return cell.effect.map { String(format: "%02X", $0.argument) } ?? "--"
        }
    }

    private func drawField(_ value: String, field: TrackerField, rect: NSRect, selectedCell: Bool, selectedColumn: Bool) {
        if selectedColumn {
            columnSelectionColor.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: -3, dy: -1), xRadius: 3, yRadius: 3).fill()
        }

        if selectedCell && cursor.field == field {
            fieldSelectionColor.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: -3, dy: -1), xRadius: 3, yRadius: 3).fill()
        }

        drawText(value, in: rect, attributes: cachedCellAttributes, insetX: 0)
    }

    private func drawText(_ value: String, in rect: NSRect, attributes: [NSAttributedString.Key: Any], insetX: CGFloat) {
        let attributed = value as NSString
        let height = cachedCellTextHeight
        let textRect = NSRect(
            x: rect.minX + insetX,
            y: rect.minY + max(0, (rect.height - height) * 0.5),
            width: rect.width - insetX,
            height: height
        )
        attributed.draw(in: textRect, withAttributes: attributes)
    }

    private func channelRect(channel: Int, rowY: CGFloat, height: CGFloat) -> NSRect {
        NSRect(
            x: PatternGridMetrics.rowHeaderWidth + CGFloat(channel) * PatternGridMetrics.channelWidth,
            y: rowY,
            width: PatternGridMetrics.channelWidth,
            height: height
        )
    }

    private func drawRowHeader(_ rowIndex: Int, y: CGFloat) {
        let rect = NSRect(x: 0, y: y, width: PatternGridMetrics.rowHeaderLabelWidth, height: PatternGridMetrics.rowHeight)
        let isActiveRow = cursor.row == rowIndex
        let value = String(format: "%02X", rowIndex)
        let attributes = rowHeaderAttributes(active: isActiveRow)
        let height = cachedRowHeaderTextHeight
        let textRect = NSRect(
            x: rect.minX,
            y: rect.minY + max(0, (rect.height - height) * 0.5),
            width: rect.width,
            height: height
        )
        if isActiveRow {
            let rawCueRect = textRect.insetBy(dx: -5, dy: -3)
            let cueX = max(rect.minX, rawCueRect.minX)
            let cueRect = NSRect(
                x: cueX,
                y: rawCueRect.minY,
                width: max(0, rawCueRect.maxX - cueX - 4),
                height: rawCueRect.height
            )
            let path = NSBezierPath(roundedRect: cueRect, xRadius: 4, yRadius: 4)
            activeRowHeaderBackgroundColor.setFill()
            path.fill()
            activeRowHeaderBorderColor.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        (value as NSString).draw(in: textRect, withAttributes: attributes)
    }

    private func visibleChannelRange(in dirtyRect: NSRect) -> Range<Int> {
        let first = max(0, Int(floor((dirtyRect.minX - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)))
        let last = min(channelCount - 1, Int(floor((dirtyRect.maxX - PatternGridMetrics.rowHeaderWidth) / PatternGridMetrics.channelWidth)))
        guard first <= last else { return 0..<0 }
        return first..<(last + 1)
    }

    private func invalidateRow(_ row: Int) {
        guard rows.indices.contains(row) else { return }
        let y = CGFloat(row) * PatternGridMetrics.rowHeight
        let visible = visibleRect
        let x = visible.width > 0 ? visible.minX : 0
        let width = visible.width > 0 ? visible.width : bounds.width
        setNeedsDisplay(NSRect(x: x, y: y, width: width, height: PatternGridMetrics.rowHeight))
    }

    private var channelSelectionColor: NSColor {
        isDark
            ? NSColor.controlAccentColor.withAlphaComponent(0.26)
            : Design.Selection.nsElementBackground(isDark: false, alpha: 0.62)
    }

    private var columnSelectionColor: NSColor {
        isDark
            ? NSColor.controlAccentColor.withAlphaComponent(0.13)
            : Design.Selection.nsElementBackground(isDark: false, alpha: 0.30)
    }

    private var fieldSelectionColor: NSColor {
        isDark
            ? NSColor.controlAccentColor.withAlphaComponent(0.52)
            : Design.Selection.nsElementBackground(isDark: false, alpha: 0.90)
    }

    private var eventSelectionColor: NSColor {
        NSColor.systemOrange.withAlphaComponent(isDark ? 0.24 : 0.18)
    }

    private var cursorRowColor: NSColor {
        if isPlaying {
            return NSColor.systemGreen.withAlphaComponent(isDark ? 0.22 : 0.14)
        }
        return Design.Selection.nsElementBackground(isDark: isDark, alpha: isDark ? 0.10 : 0.22)
    }

    private var activeRowHeaderBackgroundColor: NSColor {
        Design.Selection.nsElementBackground(isDark: isDark, alpha: isDark ? 0.26 : 0.54)
    }

    private var activeRowHeaderBorderColor: NSColor {
        Design.Selection.nsElementBorder(isDark: isDark, alpha: isDark ? 0.48 : 0.38)
    }

    private func rowHeaderAttributes(active: Bool) -> [NSAttributedString.Key: Any] {
        guard active else { return cachedRowHeaderAttributes }
        return [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: Design.Selection.nsPrimaryText(isDark: isDark),
        ]
    }

    private var channelTintColor: NSColor {
        isDark
            ? NSColor.labelColor.withAlphaComponent(0.07)
            : NSColor.controlAccentColor.withAlphaComponent(0.07)
    }

    private var channelRuleColor: NSColor {
        isDark
            ? NSColor(calibratedWhite: 0.24, alpha: 0.72)
            : NSColor.separatorColor.withAlphaComponent(0.42)
    }
}

private extension TrackerField {
    var headerGlyph: String {
        switch self {
            case .note:
                return "N"
            case .instrument:
                return "I"
            case .volume:
                return "V"
            case .effectCommand:
                return "FX"
            case .effectArgument:
                return "#"
        }
    }

    var headerSymbolName: String {
        switch self {
            case .note:
                return "music.note"
            case .instrument:
                return "pianokeys"
            case .volume:
                return "speaker.wave.2"
            case .effectCommand:
                return "fx"
            case .effectArgument:
                return "number"
        }
    }
}
