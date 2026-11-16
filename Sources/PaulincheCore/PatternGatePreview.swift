import Foundation

public enum PatternGatePreviewError: Error, Equatable, Sendable {
    case couldNotApplyPreviewPlan
}

public enum PatternGatePreviewBuilder {
    public static let rowCount = 16

    /// Builds a disposable one-channel song so the preview uses the same
    /// pattern commands and playback path as an inserted gate without touching
    /// the document.
    public static func makeSong(
        pattern gatePattern: PatternGatePattern,
        note: Note,
        amigaPeriod: UInt16? = nil,
        instrument: Instrument,
        tempo: Int,
        speed: Int,
        playbackMode: SongPlaybackMode,
        groove: [Int]
    ) throws -> PaulincheSong {
        var preview = PaulincheSong(
            title: "Gate Preview",
            channelCount: 1,
            tempo: tempo,
            speed: speed,
            playbackMode: playbackMode,
            groove: groove,
            orders: [OrderEntry(patternID: Pattern.defaultID)],
            patterns: [Pattern(id: Pattern.defaultID, rowCount: rowCount, channelCount: 1)],
            instruments: [instrument]
        )
        preview.patterns[0].rows[0].cells[0] = PatternCell(
            note: note,
            instrument: 0,
            amigaPeriod: amigaPeriod
        )

        let plan = try PatternCompositionTools.plan(
            .rhythmicGate(gatePattern),
            in: preview,
            from: PatternTimelineLocation(
                order: 0,
                row: 0,
                channel: 0,
                patternID: Pattern.defaultID
            ),
            scope: .selectedRows(0..<rowCount),
            effectConflictPolicy: .replaceAll
        )
        guard PatternCompositionTools.apply(plan, to: &preview) else {
            throw PatternGatePreviewError.couldNotApplyPreviewPlan
        }
        return preview
    }
}
