import AppKit
import AVFoundation
import PaulincheEngine
import PaulincheCore
import PaulincheIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class WaveformSliceEditorModel {
    var tracks: [WaveformSliceTrack] = []
    var selectedTrackID: UUID?
    var selection: WaveformFrameSelection?
    var statusMessage = "Drop audio or open files"
    var isLoading = false
    var loadingProgress = 0.0
    var isPlaying = false
    var zoomScale = 1.0
    var visibleStartProgress = 0.0
    var playheadFrame = 0

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var isEnginePrepared = false
    private var playbackTask: Task<Void, Never>?
    private var playbackGeneration = 0

    var selectedTrack: WaveformSliceTrack? {
        guard let selectedTrackID else { return nil }
        return tracks.first { $0.id == selectedTrackID }
    }

    var selectedDurationText: String {
        guard let selectedTrack, let selection else { return "--" }
        return Self.durationString(frames: selection.frameCount, sampleRate: selectedTrack.sampleRate)
    }

    var canPreviewSelection: Bool {
        selectedTrack != nil
    }

    var canImportSelection: Bool {
        selectedTrack != nil && selection != nil
    }

    var playheadTimeText: String {
        guard let selectedTrack else { return "--" }
        return Self.timestampString(frame: playheadFrame, sampleRate: selectedTrack.sampleRate)
    }

    var visibleDurationText: String {
        guard let selectedTrack else { return "--" }
        let visibleFrames = Int(Double(selectedTrack.frameCount) * visibleFraction)
        return Self.durationString(frames: visibleFrames, sampleRate: selectedTrack.sampleRate)
    }

    var visibleFraction: Double {
        min(1, max(1.0 / 512.0, 1.0 / zoomScale))
    }

    func openFilesWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose Audio for Slicing"
        panel.allowedContentTypes = [.audio, .movie]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        loadAudioFiles(panel.urls)
    }

    func loadAudioFiles(_ urls: [URL]) {
        let audioURLs = urls.filter(SupportedAudioSampleFile.isLikelyAudioSample)
        guard !audioURLs.isEmpty else {
            statusMessage = "No supported audio files"
            return
        }

        stop()
        isLoading = true
        loadingProgress = 0
        statusMessage = audioURLs.count == 1 ? "Loading \(audioURLs[0].lastPathComponent)" : "Loading \(audioURLs.count) files"

        Task { @MainActor [weak self] in
            guard let self else { return }
            let fileCount = max(1, audioURLs.count)
            let updateProgress: @Sendable (Double) -> Void = { [weak self] value in
                Task { @MainActor in
                    self?.loadingProgress = min(1, max(0, value))
                }
            }
            let result: (loaded: [WaveformSliceTrack], failed: [String]) = await Task.detached(priority: .userInitiated) {
                var loaded: [WaveformSliceTrack] = []
                var failed: [String] = []

                for (index, url) in audioURLs.enumerated() {
                    let baseProgress = Double(index) / Double(fileCount)
                    let fileProgressSpan = 1.0 / Double(fileCount)
                    do {
                        loaded.append(try WaveformSliceTrack.load(from: url) { fileProgress in
                            updateProgress(baseProgress + fileProgress * fileProgressSpan)
                        })
                    } catch {
                        failed.append(url.lastPathComponent)
                    }
                }

                return (loaded: loaded, failed: failed)
            }.value

            if !result.loaded.isEmpty {
                tracks.append(contentsOf: result.loaded)
                selectedTrackID = result.loaded.first?.id
                selection = nil
                playheadFrame = 0
            }

            isLoading = false
            loadingProgress = 1
            if result.loaded.isEmpty {
                statusMessage = result.failed.isEmpty ? "No audio loaded" : "Could not load \(result.failed.joined(separator: ", "))"
            } else if result.failed.isEmpty {
                statusMessage = result.loaded.count == 1 ? "Loaded \(result.loaded[0].name)" : "Loaded \(result.loaded.count) tracks"
            } else {
                statusMessage = "Loaded \(result.loaded.count), failed \(result.failed.count)"
            }
        }
    }

    func clear() {
        stop()
        tracks.removeAll()
        selectedTrackID = nil
        selection = nil
        playheadFrame = 0
        zoomScale = 1
        visibleStartProgress = 0
        loadingProgress = 0
        statusMessage = "Drop audio or open files"
    }

    func selectTrack(_ trackID: UUID) {
        selectedTrackID = trackID
        guard let track = selectedTrack else {
            selection = nil
            return
        }
        if selection == nil {
            playheadFrame = min(playheadFrame, max(0, track.frameCount - 1))
        } else {
            selection = selection?.clamped(to: track.frameCount)
        }
        clampViewport()
    }

    func setSelection(trackID: UUID, startFrame: Int, endFrame: Int) {
        selectedTrackID = trackID
        guard let track = selectedTrack else { return }
        selection = WaveformFrameSelection(startFrame: startFrame, endFrame: endFrame).clamped(to: track.frameCount)
        playheadFrame = selection?.startFrame ?? playheadFrame
        restartPreviewIfPlaying()
    }

    func setSelectionStart(trackID: UUID, frame: Int) {
        selectedTrackID = trackID
        guard let track = selectedTrack, let selection else { return }
        let startFrame = min(max(0, frame), max(0, selection.endFrame - 1))
        self.selection = WaveformFrameSelection(startFrame: startFrame, endFrame: selection.endFrame)
            .clamped(to: track.frameCount)
        playheadFrame = self.selection?.startFrame ?? playheadFrame
        restartPreviewIfPlaying()
    }

    func setSelectionEnd(trackID: UUID, frame: Int) {
        selectedTrackID = trackID
        guard let track = selectedTrack, let selection else { return }
        let endFrame = min(max(selection.startFrame + 1, frame), track.frameCount)
        self.selection = WaveformFrameSelection(startFrame: selection.startFrame, endFrame: endFrame)
            .clamped(to: track.frameCount)
        playheadFrame = self.selection?.startFrame ?? playheadFrame
        restartPreviewIfPlaying()
    }

    func moveSelection(trackID: UUID, anchorSelection: WaveformFrameSelection, deltaFrames: Int) {
        selectedTrackID = trackID
        guard let track = selectedTrack else { return }
        let length = min(anchorSelection.frameCount, track.frameCount)
        let maximumStartFrame = max(0, track.frameCount - length)
        let startFrame = min(max(0, anchorSelection.startFrame + deltaFrames), maximumStartFrame)
        selection = WaveformFrameSelection(startFrame: startFrame, endFrame: startFrame + length)
            .clamped(to: track.frameCount)
        playheadFrame = selection?.startFrame ?? playheadFrame
        restartPreviewIfPlaying()
    }

    func setPlayhead(trackID: UUID, frame: Int, clearsSelection: Bool = true) {
        selectedTrackID = trackID
        guard let track = selectedTrack else { return }
        playheadFrame = min(max(0, frame), max(0, track.frameCount - 1))
        if clearsSelection {
            selection = nil
        }
        advanceViewportIfNeeded(for: playheadFrame)
        restartPreviewIfPlaying()
    }

    func nudgePlayhead(direction: Int) {
        guard let selectedTrack else { return }
        let step = keyboardNavigationStepFrames(for: selectedTrack)
        setPlayhead(
            trackID: selectedTrack.id,
            frame: playheadFrame + (direction < 0 ? -step : step),
            clearsSelection: true
        )
    }

    func extendSelectionEdge(direction: Int) {
        guard let selectedTrack, selectedTrack.frameCount > 0 else { return }
        let step = keyboardNavigationStepFrames(for: selectedTrack)
        let currentSelection = selection?.clamped(to: selectedTrack.frameCount)
        let updatedSelection: WaveformFrameSelection

        if let currentSelection {
            if direction < 0 {
                updatedSelection = WaveformFrameSelection(
                    startFrame: max(0, currentSelection.startFrame - step),
                    endFrame: currentSelection.endFrame
                )
            } else {
                updatedSelection = WaveformFrameSelection(
                    startFrame: currentSelection.startFrame,
                    endFrame: min(selectedTrack.frameCount, currentSelection.endFrame + step)
                )
            }
        } else {
            let anchorFrame = min(max(0, playheadFrame), max(0, selectedTrack.frameCount - 1))
            let edgeFrame = direction < 0
                ? max(0, anchorFrame - step)
                : min(selectedTrack.frameCount, anchorFrame + step)
            updatedSelection = WaveformFrameSelection(startFrame: anchorFrame, endFrame: edgeFrame)
        }

        selection = updatedSelection.clamped(to: selectedTrack.frameCount)
        playheadFrame = direction < 0
            ? selection?.startFrame ?? playheadFrame
            : min(selection?.endFrame ?? playheadFrame, selectedTrack.frameCount - 1)
        advanceViewportIfNeeded(for: playheadFrame)
        restartPreviewIfPlaying()
    }

    func frame(at x: CGFloat, width: CGFloat, in track: WaveformSliceTrack) -> Int {
        guard width > 0, track.frameCount > 0 else { return 0 }
        let localProgress = Double(min(1, max(0, x / width)))
        let progress = visibleStartProgress + localProgress * visibleFraction
        return min(track.frameCount - 1, max(0, Int((progress * Double(track.frameCount)).rounded(.down))))
    }

    func zoomWaveform(deltaY: CGFloat, anchorX: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        let oldVisibleFraction = visibleFraction
        let anchorProgress = visibleStartProgress + Double(min(1, max(0, anchorX / width))) * oldVisibleFraction
        let factor = pow(1.0075, Double(deltaY))
        zoomScale = min(512, max(1, zoomScale * factor))
        visibleStartProgress = anchorProgress - Double(min(1, max(0, anchorX / width))) * visibleFraction
        clampViewport()
    }

    private func keyboardNavigationStepFrames(for track: WaveformSliceTrack) -> Int {
        let visibleFrameCount = max(1, Int((Double(track.frameCount) * visibleFraction).rounded()))
        return max(1, visibleFrameCount / 96)
    }

    func panWaveform(deltaX: CGFloat, width: CGFloat) {
        guard width > 0, zoomScale > 1 else { return }
        visibleStartProgress += Double(deltaX / width) * visibleFraction
        clampViewport()
    }

    func panVisibleRange(_ visibleFractions: Double) {
        guard zoomScale > 1 else { return }
        visibleStartProgress += visibleFractions * visibleFraction
        clampViewport()
    }

    func centerVisibleRange(atProgress progress: Double) {
        guard zoomScale > 1 else { return }
        visibleStartProgress = min(1, max(0, progress)) - visibleFraction * 0.5
        clampViewport()
    }

    func setOverviewPosition(trackID: UUID, progress: Double) {
        selectedTrackID = trackID
        let clampedProgress = min(1, max(0, progress))
        centerVisibleRange(atProgress: clampedProgress)
        guard let track = selectedTrack, track.frameCount > 0 else { return }
        let frame = Int((clampedProgress * Double(track.frameCount)).rounded(.down))
        setPlayhead(
            trackID: track.id,
            frame: min(track.frameCount - 1, max(0, frame)),
            clearsSelection: false
        )
    }

    func zoomToSelection() {
        guard let selectedTrack,
              let selection,
              selectedTrack.frameCount > 0
        else { return }

        let selectionFraction = Double(selection.frameCount) / Double(selectedTrack.frameCount)
        guard selectionFraction > 0 else { return }
        zoomScale = min(512, max(1, 1 / selectionFraction))
        visibleStartProgress = Double(selection.startFrame) / Double(selectedTrack.frameCount)
        clampViewport()
    }

    func autoPanDuringSelectionDrag(locationX: CGFloat, width: CGFloat) {
        guard zoomScale > 1, width > 0 else { return }
        let edgeZone = min(max(48, width * 0.08), 96)
        if locationX < edgeZone {
            let ratio = min(1.5, max(0, (edgeZone - locationX) / edgeZone))
            panVisibleRange(-Double(ratio) * 0.045)
        } else if locationX > width - edgeZone {
            let ratio = min(1.5, max(0, (locationX - (width - edgeZone)) / edgeZone))
            panVisibleRange(Double(ratio) * 0.045)
        }
    }

    func jumpViewportToStart() {
        visibleStartProgress = 0
    }

    func jumpViewportToEnd() {
        visibleStartProgress = max(0, 1 - visibleFraction)
    }

    func selectAdjacentTrack(delta: Int) {
        guard let selectedTrackID,
              let index = tracks.firstIndex(where: { $0.id == selectedTrackID })
        else { return }
        let nextIndex = min(tracks.count - 1, max(0, index + delta))
        selectTrack(tracks[nextIndex].id)
    }

    func togglePreviewPlayback() {
        if isPlaying {
            stop()
        } else {
            playPreview()
        }
    }

    func playPreview() {
        guard let range = previewPlaybackRange(),
              let selectedTrack,
              let buffer = selectedTrack.buffer(for: range)
        else {
            statusMessage = "Load audio first"
            return
        }

        stop()
        playbackGeneration += 1
        let generation = playbackGeneration
        do {
            try prepareEngine(for: buffer.format)
            player.scheduleBuffer(buffer, at: nil, options: []) { [weak self] in
                Task { @MainActor in
                    self?.finishPlayback(generation: generation, endFrame: range.endFrame)
                }
            }
            player.play()
            isPlaying = true
            playheadFrame = range.startFrame
            startPlayheadTracking(startFrame: range.startFrame, endFrame: range.endFrame)
            statusMessage = selection == nil ? "Playing from playhead" : "Playing selection"
        } catch {
            playbackTask?.cancel()
            playbackTask = nil
            isPlaying = false
            statusMessage = "Preview failed: \(error.localizedDescription)"
        }
    }

    func stop() {
        playbackGeneration += 1
        playbackTask?.cancel()
        playbackTask = nil
        if player.isPlaying {
            player.stop()
        }
        isPlaying = false
    }

    func importSelectedInstrument(into appModel: PaulincheAppModel) {
        guard let selectedTrack, let buffer = selectedAudioBuffer() else {
            statusMessage = "Select a slice first"
            return
        }

        do {
            let sample = try SampleImporter.importSampleInstrument(from: buffer, name: instrumentName(for: selectedTrack))
            appModel.importSampleInstruments([.sample(sample)])
            statusMessage = "Imported \(sample.name)"
        } catch {
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
    }

    private func previewPlaybackRange() -> WaveformFrameSelection? {
        guard let selectedTrack else { return nil }
        if let selection {
            return selection.clamped(to: selectedTrack.frameCount)
        }
        return WaveformFrameSelection(startFrame: playheadFrame, endFrame: selectedTrack.frameCount)
            .clamped(to: selectedTrack.frameCount)
    }

    private func selectedAudioBuffer() -> AVAudioPCMBuffer? {
        guard let selectedTrack, let selection else { return nil }
        return selectedTrack.buffer(for: selection)
    }

    private func restartPreviewIfPlaying() {
        guard isPlaying else { return }
        playPreview()
    }

    private func startPlayheadTracking(startFrame: Int, endFrame: Int) {
        playbackTask?.cancel()
        playbackTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.isPlaying else { return }
                if let nodeTime = self.player.lastRenderTime,
                   let playerTime = self.player.playerTime(forNodeTime: nodeTime) {
                    let frame = startFrame + Int(playerTime.sampleTime)
                    self.playheadFrame = min(max(startFrame, frame), endFrame)
                    self.advanceViewportIfNeeded(for: self.playheadFrame)
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func advanceViewportIfNeeded(for frame: Int) {
        guard zoomScale > 1,
              let selectedTrack,
              selectedTrack.frameCount > 0
        else { return }

        let progress = Double(frame) / Double(selectedTrack.frameCount)
        let positionInVisibleRange = (progress - visibleStartProgress) / visibleFraction
        if positionInVisibleRange > 0.78 {
            visibleStartProgress = progress - visibleFraction * 0.32
            clampViewport()
        } else if positionInVisibleRange < 0.08 {
            visibleStartProgress = progress - visibleFraction * 0.24
            clampViewport()
        }
    }

    private func finishPlayback(generation: Int, endFrame: Int) {
        guard playbackGeneration == generation else { return }
        playbackTask?.cancel()
        playbackTask = nil
        playheadFrame = endFrame
        isPlaying = false
    }

    private func clampViewport() {
        let maximumStart = max(0, 1 - visibleFraction)
        visibleStartProgress = min(max(0, visibleStartProgress), maximumStart)
        if zoomScale <= 1 {
            visibleStartProgress = 0
        }
    }

    private func instrumentName(for track: WaveformSliceTrack) -> String {
        guard let selection else { return track.name }
        let start = Self.timestampString(frame: selection.startFrame, sampleRate: track.sampleRate)
        let end = Self.timestampString(frame: selection.endFrame, sampleRate: track.sampleRate)
        return "\(track.name) \(start)-\(end)"
    }

    private func prepareEngine(for format: AVAudioFormat) throws {
        if !isEnginePrepared {
            AudioOutputSelection.shared.register(engine, owner: self)
            engine.attach(player)
            isEnginePrepared = true
        }
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        if !engine.isRunning {
            try engine.start()
        }
    }

    static func durationString(frames: Int, sampleRate: Double) -> String {
        guard sampleRate > 0 else { return "--" }
        return AppUnitFormatter.decimal(Double(frames) / sampleRate, fractionDigits: 3, unit: "s")
    }

    static func timestampString(frame: Int, sampleRate: Double) -> String {
        guard sampleRate > 0 else { return "0.000" }
        return String(format: "%.3f", Double(frame) / sampleRate)
    }
}

struct WaveformSliceTrack: Identifiable, Equatable, Sendable {
    var id = UUID()
    var url: URL
    var name: String
    var sampleRate: Double
    var channelCount: Int
    var frameCount: Int
    var peakLevels: [WaveformPeakLevel]
    var buffer: SendableAudioBuffer

    static func load(from url: URL, progress: @escaping @Sendable (Double) -> Void) throws -> WaveformSliceTrack {
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(file.length)
        ) else {
            throw WaveformSliceEditorError.unreadableBuffer
        }
        try read(file: file, into: buffer) { readProgress in
            progress(readProgress * 0.82)
        }
        guard let channelData = buffer.floatChannelData else {
            throw WaveformSliceEditorError.unreadableBuffer
        }

        let frameCount = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        let peakLevels = WaveformPeakLevel.makeLevels(
            channelData: channelData,
            channelCount: channelCount,
            frameCount: frameCount
        ) { levelsProgress in
            progress(0.82 + levelsProgress * 0.18)
        }
        progress(1)

        return WaveformSliceTrack(
            url: url,
            name: url.deletingPathExtension().lastPathComponent,
            sampleRate: buffer.format.sampleRate,
            channelCount: channelCount,
            frameCount: frameCount,
            peakLevels: peakLevels,
            buffer: SendableAudioBuffer(buffer)
        )
    }

    func buffer(for selection: WaveformFrameSelection) -> AVAudioPCMBuffer? {
        let clamped = selection.clamped(to: frameCount)
        guard clamped.frameCount > 0,
              let output = AVAudioPCMBuffer(
                pcmFormat: buffer.value.format,
                frameCapacity: AVAudioFrameCount(clamped.frameCount)
              ),
              let sourceData = buffer.value.floatChannelData,
              let outputData = output.floatChannelData
        else { return nil }

        output.frameLength = AVAudioFrameCount(clamped.frameCount)
        for channel in 0..<Int(buffer.value.format.channelCount) {
            outputData[channel].update(from: sourceData[channel].advanced(by: clamped.startFrame), count: clamped.frameCount)
        }
        return output
    }

    func visiblePeaks(startFrame: Int, endFrame: Int, columns: Int) -> [WaveformPeak] {
        guard columns > 0,
              frameCount > 0,
              let channelData = buffer.value.floatChannelData
        else { return [] }

        let channelCount = Int(buffer.value.format.channelCount)
        let start = min(max(0, startFrame), max(0, frameCount - 1))
        let end = min(max(start + 1, endFrame), frameCount)
        let visibleFrameCount = max(1, end - start)

        return (0..<columns).map { column in
            let columnStart = start + Int((Double(column) * Double(visibleFrameCount) / Double(columns)).rounded(.down))
            let columnEnd = start + Int((Double(column + 1) * Double(visibleFrameCount) / Double(columns)).rounded(.up))
            let clampedEnd = min(end, max(columnStart + 1, columnEnd))
            var minimum: Float = 1
            var maximum: Float = -1
            var previousSample: Float?
            var zeroCrossingCount = 0
            if columnStart > 0 {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += channelData[channel][columnStart - 1]
                }
                previousSample = min(1, max(-1, sum / Float(channelCount)))
            }

            for frame in columnStart..<clampedEnd {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += channelData[channel][frame]
                }
                let sample = min(1, max(-1, sum / Float(channelCount)))
                minimum = min(minimum, sample)
                maximum = max(maximum, sample)
                if let previousSample, WaveformPeak.crossesZero(from: previousSample, to: sample) {
                    zeroCrossingCount += 1
                }
                previousSample = sample
            }

            return WaveformPeak(
                minimum: minimum,
                maximum: maximum,
                zeroCrossings: zeroCrossingCount,
                frameCount: clampedEnd - columnStart
            )
        }
    }

    func cachedPeaks(startFrame: Int, endFrame: Int, columns: Int, framesPerColumn: Double) -> [WaveformPeak] {
        guard columns > 0, !peakLevels.isEmpty else { return [] }
        let level = peakLevels.bestLevel(forFramesPerColumn: framesPerColumn)
        let start = min(max(0, startFrame), max(0, frameCount - 1))
        let end = min(max(start + 1, endFrame), frameCount)
        let visibleFrameCount = max(1, end - start)

        return (0..<columns).map { column in
            let columnStartFrame = start + Int((Double(column) * Double(visibleFrameCount) / Double(columns)).rounded(.down))
            let columnEndFrame = start + Int((Double(column + 1) * Double(visibleFrameCount) / Double(columns)).rounded(.up))
            return level.peak(startFrame: columnStartFrame, endFrame: min(end, max(columnStartFrame + 1, columnEndFrame)))
        }
    }

    private static func read(
        file: AVAudioFile,
        into buffer: AVAudioPCMBuffer,
        progress: (Double) -> Void
    ) throws {
        guard let outputData = buffer.floatChannelData else {
            throw WaveformSliceEditorError.unreadableBuffer
        }

        let expectedFrameCount = max(1, Int(file.length))
        let channelCount = Int(file.processingFormat.channelCount)
        let chunkFrameCount = min(max(Int(file.processingFormat.sampleRate / 4), 16_384), 262_144)
        guard let chunk = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(chunkFrameCount)
        ) else {
            throw WaveformSliceEditorError.unreadableBuffer
        }

        var writtenFrameCount = 0
        while writtenFrameCount < expectedFrameCount {
            let remainingFrameCount = expectedFrameCount - writtenFrameCount
            let requestedFrameCount = AVAudioFrameCount(min(chunkFrameCount, remainingFrameCount))
            try file.read(into: chunk, frameCount: requestedFrameCount)
            let framesRead = Int(chunk.frameLength)
            guard framesRead > 0, let chunkData = chunk.floatChannelData else { break }

            for channel in 0..<channelCount {
                outputData[channel].advanced(by: writtenFrameCount).update(from: chunkData[channel], count: framesRead)
            }
            writtenFrameCount += framesRead
            buffer.frameLength = AVAudioFrameCount(writtenFrameCount)
            progress(Double(writtenFrameCount) / Double(expectedFrameCount))
        }
    }
}

struct WaveformPeak: Equatable, Sendable {
    var minimum: Float
    var maximum: Float
    var zeroCrossings = 0
    var frameCount = 0

    var magnitude: Float {
        max(abs(minimum), abs(maximum))
    }

    var zeroCrossingDensity: Double {
        guard frameCount > 1 else { return 0 }
        return min(1, Double(zeroCrossings) / Double(frameCount - 1))
    }

    static func crossesZero(from previous: Float, to sample: Float) -> Bool {
        (previous < 0 && sample >= 0) || (previous > 0 && sample <= 0)
    }
}

struct WaveformPeakLevel: Equatable, Sendable {
    var bucketSize: Int
    var peaks: [WaveformPeak]

    func peak(startFrame: Int, endFrame: Int) -> WaveformPeak {
        guard !peaks.isEmpty else { return WaveformPeak(minimum: 0, maximum: 0) }
        let startBucket = min(peaks.count - 1, max(0, startFrame / bucketSize))
        let endBucket = min(peaks.count, max(startBucket + 1, (endFrame + bucketSize - 1) / bucketSize))
        let slice = peaks[startBucket..<endBucket]
        return WaveformPeak(
            minimum: slice.lazy.map(\.minimum).min() ?? 0,
            maximum: slice.lazy.map(\.maximum).max() ?? 0,
            zeroCrossings: slice.lazy.map(\.zeroCrossings).reduce(0, +),
            frameCount: slice.lazy.map(\.frameCount).reduce(0, +)
        )
    }

    static func makeLevels(
        channelData: UnsafePointer<UnsafeMutablePointer<Float>>,
        channelCount: Int,
        frameCount: Int,
        progress: ((Double) -> Void)? = nil
    ) -> [WaveformPeakLevel] {
        guard frameCount > 0, channelCount > 0 else { return [] }
        let baseBucketSize = 64
        var levels = [makeBaseLevel(
            channelData: channelData,
            channelCount: channelCount,
            frameCount: frameCount,
            bucketSize: baseBucketSize
        ) { baseProgress in
            progress?(baseProgress * 0.82)
        }]

        while let previous = levels.last,
              previous.bucketSize < 65_536,
              previous.peaks.count > 1 {
            levels.append(previous.coalesced(bucketMultiplier: 4))
            progress?(0.82 + (Double(levels.count - 1) / 5.0) * 0.18)
        }

        progress?(1)
        return levels
    }

    private static func makeBaseLevel(
        channelData: UnsafePointer<UnsafeMutablePointer<Float>>,
        channelCount: Int,
        frameCount: Int,
        bucketSize: Int,
        progress: ((Double) -> Void)? = nil
    ) -> WaveformPeakLevel {
        let bucketCount = (frameCount + bucketSize - 1) / bucketSize
        var peaks: [WaveformPeak] = []
        peaks.reserveCapacity(bucketCount)

        for bucket in 0..<bucketCount {
            let start = bucket * bucketSize
            let end = min(frameCount, start + bucketSize)
            var minimum: Float = 1
            var maximum: Float = -1
            var previousSample: Float?
            var zeroCrossingCount = 0
            if start > 0 {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += channelData[channel][start - 1]
                }
                previousSample = min(1, max(-1, sum / Float(channelCount)))
            }

            for frame in start..<end {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += channelData[channel][frame]
                }
                let sample = min(1, max(-1, sum / Float(channelCount)))
                minimum = min(minimum, sample)
                maximum = max(maximum, sample)
                if let previousSample, WaveformPeak.crossesZero(from: previousSample, to: sample) {
                    zeroCrossingCount += 1
                }
                previousSample = sample
            }

            peaks.append(WaveformPeak(
                minimum: minimum,
                maximum: maximum,
                zeroCrossings: zeroCrossingCount,
                frameCount: end - start
            ))
            if bucket.isMultiple(of: 512) {
                progress?(Double(bucket) / Double(bucketCount))
            }
        }

        progress?(1)
        return WaveformPeakLevel(bucketSize: bucketSize, peaks: peaks)
    }

    private func coalesced(bucketMultiplier: Int) -> WaveformPeakLevel {
        let nextBucketSize = bucketSize * bucketMultiplier
        let nextPeakCount = (peaks.count + bucketMultiplier - 1) / bucketMultiplier
        var nextPeaks: [WaveformPeak] = []
        nextPeaks.reserveCapacity(nextPeakCount)

        for group in 0..<nextPeakCount {
            let start = group * bucketMultiplier
            let end = min(peaks.count, start + bucketMultiplier)
            let groupPeaks = peaks[start..<end]
            nextPeaks.append(WaveformPeak(
                minimum: groupPeaks.lazy.map(\.minimum).min() ?? 0,
                maximum: groupPeaks.lazy.map(\.maximum).max() ?? 0,
                zeroCrossings: groupPeaks.lazy.map(\.zeroCrossings).reduce(0, +),
                frameCount: groupPeaks.lazy.map(\.frameCount).reduce(0, +)
            ))
        }

        return WaveformPeakLevel(bucketSize: nextBucketSize, peaks: nextPeaks)
    }
}

private extension [WaveformPeakLevel] {
    func bestLevel(forFramesPerColumn framesPerColumn: Double) -> WaveformPeakLevel {
        let targetBucketSize = Swift.max(1, Int(framesPerColumn / 2))
        return last { $0.bucketSize <= targetBucketSize } ?? self[0]
    }
}

struct WaveformFrameSelection: Equatable, Sendable {
    var startFrame: Int
    var endFrame: Int

    var frameCount: Int {
        max(0, endFrame - startFrame)
    }

    init(startFrame: Int, endFrame: Int) {
        self.startFrame = min(startFrame, endFrame)
        self.endFrame = max(startFrame, endFrame)
        if self.endFrame == self.startFrame {
            self.endFrame += 1
        }
    }

    func clamped(to frameCount: Int) -> WaveformFrameSelection {
        guard frameCount > 0 else { return WaveformFrameSelection(startFrame: 0, endFrame: 1) }
        let start = min(max(0, startFrame), frameCount - 1)
        let end = min(max(start + 1, endFrame), frameCount)
        return WaveformFrameSelection(startFrame: start, endFrame: end)
    }
}

final class SendableAudioBuffer: @unchecked Sendable, Equatable {
    let value: AVAudioPCMBuffer

    init(_ value: AVAudioPCMBuffer) {
        self.value = value
    }

    static func == (lhs: SendableAudioBuffer, rhs: SendableAudioBuffer) -> Bool {
        lhs === rhs
    }
}

enum WaveformSliceEditorError: LocalizedError {
    case unreadableBuffer

    var errorDescription: String? {
        switch self {
            case .unreadableBuffer:
                "The audio buffer could not be decoded."
        }
    }
}

struct WaveformSliceEditorView: View {
    @Bindable var model: PaulincheAppModel
    @Environment(\.dismiss) private var dismiss
    @State private var editor = WaveformSliceEditorModel()
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            content
            Divider()
            footer
        }
        .frame(minWidth: 920, minHeight: 620)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay {
            WaveformKeyboardView { event in
                handleKeyboard(event)
            }
        }
        .onDrop(of: SupportedAudioSampleFile.dropContentTypes, isTargeted: $isDropTargeted) { providers in
            loadSliceEditorDroppedFileURLs(from: providers) { urls in
                editor.loadAudioFiles(urls)
            }
        }
        .onAppear {
            loadPendingSliceEditorAudio()
        }
        .onChange(of: model.pendingSliceEditorAudioLoad?.id) { _, _ in
            loadPendingSliceEditorAudio()
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: Design.Radius.panel)
                    .fill(Color.accentColor.opacity(0.16))
                    .overlay {
                        RoundedRectangle(cornerRadius: Design.Radius.panel)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    }
                    .overlay {
                        Label("Drop audio to slice", systemImage: "waveform.badge.plus")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
    }

    private func loadPendingSliceEditorAudio() {
        guard let urls = model.consumePendingSliceEditorAudioLoad() else { return }
        editor.loadAudioFiles(urls)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button {
                editor.openFilesWithPanel()
            } label: {
                Label("Open", systemImage: "folder")
            }

            Button {
                editor.togglePreviewPlayback()
            } label: {
                Label(editor.isPlaying ? "Pause" : "Play", systemImage: editor.isPlaying ? "pause.fill" : "play.fill")
            }
            .disabled(!editor.canPreviewSelection)

            Button {
                editor.stop()
            } label: {
                Label("Stop", systemImage: "stop.fill")
            }
            .disabled(!editor.isPlaying)

            Divider()
                .frame(height: 20)

            Button {
                editor.importSelectedInstrument(into: model)
            } label: {
                Label("Add Instrument", systemImage: "plus")
            }
            .disabled(!editor.canImportSelection)
            .keyboardShortcut(.return, modifiers: [.command])

            Divider()
                .frame(height: 20)

            Button {
                editor.zoomScale = 1
                editor.visibleStartProgress = 0
            } label: {
                Label("Reset Zoom", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
            }
            .disabled(editor.zoomScale <= 1)

            Text("\(Int(editor.zoomScale.rounded()))x")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)

            Spacer()

            if let track = editor.selectedTrack {
                Text(track.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            Text("\(AppUnitFormatter.integer(track.channelCount, unit: "ch")) · \(AppUnitFormatter.integer(Int(track.sampleRate), unit: "Hz")) · \(WaveformSliceEditorModel.durationString(frames: track.frameCount, sampleRate: track.sampleRate))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Button {
                editor.clear()
            } label: {
                Label("Clear", systemImage: "trash")
            }
            .disabled(editor.tracks.isEmpty)

            Button("Close") {
                editor.stop()
                dismiss()
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var content: some View {
        VStack(spacing: 0) {
            trackStrip
            Divider()
            waveformStage
            Divider()
            sliceCommandBar
        }
    }

    private var trackStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if editor.tracks.isEmpty {
                    Text("Open or drop audio")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                } else {
                    ForEach(editor.tracks) { track in
                        Button {
                            editor.selectTrack(track.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: editor.selectedTrackID == track.id ? "waveform.circle.fill" : "waveform")
                                Text(track.name)
                                    .lineLimit(1)
                                Text(WaveformSliceEditorModel.durationString(frames: track.frameCount, sampleRate: track.sampleRate))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                editor.selectedTrackID == track.id
                                    ? Color.accentColor.opacity(0.16)
                                    : Color(nsColor: .controlBackgroundColor),
                                in: RoundedRectangle(cornerRadius: Design.Radius.section)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var waveformStage: some View {
        ZStack {
            if let track = editor.selectedTrack {
                WaveformSliceTrackRow(editor: editor, track: track)
                    .padding(14)
            } else {
                ContentUnavailableView("No Audio", systemImage: "waveform", description: Text("Open or drop WAV, AIFF, CAF, M4A, MP3, or FLAC files."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.35))
    }

    private var sliceCommandBar: some View {
        HStack(spacing: 16) {
            Label(AppUnitFormatter.measured(editor.playheadTimeText, unit: "s"), systemImage: "playhead.right")
                .font(.caption.monospacedDigit())
            if let track = editor.selectedTrack, let selection = editor.selection {
                Label(
                    "\(AppUnitFormatter.measured("\(WaveformSliceEditorModel.timestampString(frame: selection.startFrame, sampleRate: track.sampleRate))–\(WaveformSliceEditorModel.timestampString(frame: selection.endFrame, sampleRate: track.sampleRate))", unit: "s")) · \(editor.selectedDurationText)",
                    systemImage: "selection.pin.in.out"
                )
                .font(.caption.monospacedDigit())
            } else {
                Text("Click sets playhead · drag selects a slice")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Button {
                editor.importSelectedInstrument(into: model)
            } label: {
                Label("Add Instrument", systemImage: "plus")
            }
            .disabled(!editor.canImportSelection)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var footer: some View {
        HStack {
            if editor.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(editor.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if editor.isLoading {
                    ProgressView(value: editor.loadingProgress, total: 1)
                        .frame(width: 260)
                }
            }
            Spacer()
            Text("Space plays · ←/→ move playhead · ⇧←/⇧→ extend selection · ⌘G zooms selection · drag selects · wheel zooms")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func handleKeyboard(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let semanticFlags = flags.subtracting([.numericPad, .function])
        if semanticFlags == .command,
           event.charactersIgnoringModifiers?.lowercased() == "g" {
            editor.zoomToSelection()
            return true
        }

        let extendsSelection = semanticFlags.contains(.shift)
        guard semanticFlags.subtracting([.shift]).isEmpty else { return false }

        switch event.keyCode {
            case 49:
                editor.togglePreviewPlayback()
                return true
            case 123:
                if extendsSelection {
                    editor.extendSelectionEdge(direction: -1)
                } else {
                    editor.nudgePlayhead(direction: -1)
                }
                return true
            case 124:
                if extendsSelection {
                    editor.extendSelectionEdge(direction: 1)
                } else {
                    editor.nudgePlayhead(direction: 1)
                }
                return true
            case 126:
                editor.selectAdjacentTrack(delta: -1)
                return true
            case 125:
                editor.selectAdjacentTrack(delta: 1)
                return true
            case 115:
                editor.jumpViewportToStart()
                return true
            case 119:
                editor.jumpViewportToEnd()
                return true
            case 116:
                editor.panVisibleRange(-0.9)
                return true
            case 121:
                editor.panVisibleRange(0.9)
                return true
            default:
                return false
        }
    }
}

private struct WaveformSliceTrackRow: View {
    @Bindable var editor: WaveformSliceEditorModel
    var track: WaveformSliceTrack
    @State private var sliceDragMode: WaveformSliceDragMode?

    var isSelected: Bool {
        editor.selectedTrackID == track.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(track.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(isSelected ? "Visible \(editor.visibleDurationText)" : WaveformSliceEditorModel.durationString(frames: track.frameCount, sampleRate: track.sampleRate))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            GeometryReader { proxy in
                WaveformOverviewCanvas(
                    track: track,
                    selection: isSelected ? editor.selection : nil,
                    playheadFrame: isSelected ? editor.playheadFrame : 0,
                    visibleStartProgress: isSelected ? editor.visibleStartProgress : 0,
                    visibleFraction: isSelected ? editor.visibleFraction : 1
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isSelected else { return }
                            let progress = Double(min(1, max(0, value.location.x / max(1, proxy.size.width))))
                            editor.setOverviewPosition(trackID: track.id, progress: progress)
                        }
                )
                .accessibilityLabel("\(track.name) overview waveform")
            }
            .frame(height: 48)

            GeometryReader { proxy in
                WaveformSliceCanvas(
                    track: track,
                    selection: isSelected ? editor.selection : nil,
                    isSelected: isSelected,
                    playheadFrame: isSelected ? editor.playheadFrame : 0,
                    visibleStartProgress: isSelected ? editor.visibleStartProgress : 0,
                    visibleFraction: isSelected ? editor.visibleFraction : 1
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if sliceDragMode == nil {
                                sliceDragMode = dragMode(at: value.startLocation.x, width: proxy.size.width)
                            }
                            editor.autoPanDuringSelectionDrag(locationX: value.location.x, width: proxy.size.width)
                            let frame = editor.frame(at: value.location.x, width: proxy.size.width, in: track)
                            switch sliceDragMode {
                                case let .create(anchorFrame):
                                    editor.setSelection(trackID: track.id, startFrame: anchorFrame, endFrame: frame)
                                case .resizeStart:
                                    editor.setSelectionStart(trackID: track.id, frame: frame)
                                case .resizeEnd:
                                    editor.setSelectionEnd(trackID: track.id, frame: frame)
                                case let .move(anchorSelection, anchorFrame):
                                    editor.moveSelection(
                                        trackID: track.id,
                                        anchorSelection: anchorSelection,
                                        deltaFrames: frame - anchorFrame
                                    )
                                case nil:
                                    break
                            }
                        }
                        .onEnded { _ in
                            sliceDragMode = nil
                        }
                )
                .simultaneousGesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            let frame = editor.frame(at: value.location.x, width: proxy.size.width, in: track)
                            editor.setPlayhead(trackID: track.id, frame: frame)
                        }
                )
                .overlay {
                    WaveformScrollWheelView { event in
                        if abs(event.deltaX) > abs(event.deltaY) {
                            editor.panWaveform(deltaX: event.deltaX, width: proxy.size.width)
                        } else {
                            editor.zoomWaveform(deltaY: event.deltaY, anchorX: event.locationX, width: proxy.size.width)
                        }
                    }
                }
                .overlay {
                    WaveformSliceCursorView(
                        trackFrameCount: track.frameCount,
                        selection: isSelected ? editor.selection : nil,
                        visibleStartProgress: isSelected ? editor.visibleStartProgress : 0,
                        visibleFraction: isSelected ? editor.visibleFraction : 1
                    )
                }
                .accessibilityLabel("\(track.name) waveform")
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func dragMode(at x: CGFloat, width: CGFloat) -> WaveformSliceDragMode {
        if let selection = editor.selection {
            switch selectionHit(at: x, width: width, selection: selection) {
                case .startBoundary:
                    return .resizeStart
                case .endBoundary:
                    return .resizeEnd
                case .body:
                    return .move(
                        anchorSelection: selection,
                        anchorFrame: editor.frame(at: x, width: width, in: track)
                    )
                case nil:
                    break
            }
        }
        return .create(anchorFrame: editor.frame(at: x, width: width, in: track))
    }

    private func selectionHit(
        at x: CGFloat,
        width: CGFloat,
        selection: WaveformFrameSelection
    ) -> WaveformSelectionHit? {
        guard width > 0, track.frameCount > 0 else { return nil }
        let handleHitWidth: CGFloat = 10
        let startX = selectionBoundaryX(frame: selection.startFrame, width: width)
        let endX = selectionBoundaryX(frame: selection.endFrame, width: width)
        let startDistance = abs(x - startX)
        let endDistance = abs(x - endX)
        if min(startDistance, endDistance) <= handleHitWidth {
            return startDistance <= endDistance ? .startBoundary : .endBoundary
        }

        let leftX = min(startX, endX)
        let rightX = max(startX, endX)
        return x >= leftX && x <= rightX ? .body : nil
    }

    private func selectionBoundaryX(frame: Int, width: CGFloat) -> CGFloat {
        let progress = Double(frame) / Double(max(1, track.frameCount))
        return CGFloat((progress - editor.visibleStartProgress) / editor.visibleFraction) * width
    }
}

private enum WaveformSliceDragMode: Equatable {
    case create(anchorFrame: Int)
    case resizeStart
    case resizeEnd
    case move(anchorSelection: WaveformFrameSelection, anchorFrame: Int)
}

private enum WaveformSelectionHit {
    case startBoundary
    case endBoundary
    case body
}

private struct WaveformOverviewCanvas: View {
    @Environment(\.colorScheme) private var colorScheme

    var track: WaveformSliceTrack
    var selection: WaveformFrameSelection?
    var playheadFrame: Int
    var visibleStartProgress: Double
    var visibleFraction: Double

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .color(Design.SliceCanvas.overviewBackground(colorScheme: colorScheme)))

            guard track.frameCount > 0, size.width > 1, size.height > 1 else { return }
            let columns = max(2, Int(size.width.rounded(.down)))
            let peaks = track.cachedPeaks(
                startFrame: 0,
                endFrame: track.frameCount,
                columns: columns,
                framesPerColumn: Double(track.frameCount) / Double(columns)
            )
            guard !peaks.isEmpty else { return }

            let midY = size.height * 0.5
            let peak = max(0.001, peaks.lazy.map(\.magnitude).max() ?? 1)
            let gain = min(4.5, CGFloat(0.82 / peak))
            var envelope = Path()
            for column in 0..<columns {
                let columnPeak = peaks[min(column, peaks.count - 1)]
                let x = CGFloat(column) + 0.5
                let minimum = min(1, max(-1, CGFloat(columnPeak.minimum) * gain))
                let maximum = min(1, max(-1, CGFloat(columnPeak.maximum) * gain))
                let topY = midY - maximum * midY
                let bottomY = midY - minimum * midY
                envelope.move(to: CGPoint(x: x, y: topY))
                envelope.addLine(to: CGPoint(x: x, y: bottomY))
            }
            context.stroke(envelope, with: .color(Design.SliceCanvas.overviewEnvelope(colorScheme: colorScheme)), lineWidth: 1)

            if let selection {
                let startX = CGFloat(Double(selection.startFrame) / Double(track.frameCount)) * size.width
                let endX = CGFloat(Double(selection.endFrame) / Double(track.frameCount)) * size.width
                let selectionRect = CGRect(x: min(startX, endX), y: 0, width: max(1, abs(endX - startX)), height: size.height)
                context.fill(Path(selectionRect), with: .color(Design.SliceCanvas.selectionFill(colorScheme: colorScheme)))
            }

            let visibleX = CGFloat(visibleStartProgress) * size.width
            let visibleWidth = max(2, CGFloat(visibleFraction) * size.width)
            let visibleRect = CGRect(x: visibleX, y: 1, width: visibleWidth, height: max(1, size.height - 2))
            context.fill(Path(visibleRect), with: .color(Design.SliceCanvas.overviewVisibleFill(colorScheme: colorScheme)))
            context.stroke(Path(visibleRect), with: .color(Design.SliceCanvas.overviewVisibleStroke(colorScheme: colorScheme)), lineWidth: 1.5)

            let playheadX = CGFloat(Double(playheadFrame) / Double(track.frameCount)) * size.width
            if playheadX >= -1, playheadX <= size.width + 1 {
                var playhead = Path()
                playhead.move(to: CGPoint(x: playheadX, y: 0))
                playhead.addLine(to: CGPoint(x: playheadX, y: size.height))
                context.stroke(playhead, with: .color(Design.SliceCanvas.playheadStroke(colorScheme: colorScheme)), lineWidth: 1.25)
            }

            context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Design.SliceCanvas.overviewBorder(colorScheme: colorScheme)), lineWidth: 1)
        }
        .clipShape(.rect(cornerRadius: Design.Radius.tile))
    }
}

private struct WaveformSliceCanvas: View {
    @Environment(\.colorScheme) private var colorScheme

    var track: WaveformSliceTrack
    var selection: WaveformFrameSelection?
    var isSelected: Bool
    var playheadFrame: Int
    var visibleStartProgress: Double
    var visibleFraction: Double

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: Design.SliceCanvas.canvasGradient(colorScheme: colorScheme)),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            let midY = size.height * 0.5
            var center = Path()
            center.move(to: CGPoint(x: 0, y: midY))
            center.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(center, with: .color(Design.SliceCanvas.centerLine(colorScheme: colorScheme)), lineWidth: 1)

            if let selection, track.frameCount > 0 {
                let startProgress = Double(selection.startFrame) / Double(track.frameCount)
                let endProgress = Double(selection.endFrame) / Double(track.frameCount)
                let startX = CGFloat((startProgress - visibleStartProgress) / visibleFraction) * size.width
                let endX = CGFloat((endProgress - visibleStartProgress) / visibleFraction) * size.width
                let selectionRect = CGRect(x: min(startX, endX), y: 0, width: max(1, abs(endX - startX)), height: size.height)
                context.fill(
                    Path(selectionRect),
                    with: .linearGradient(
                        Gradient(colors: Design.SliceCanvas.selectionGradient(colorScheme: colorScheme)),
                        startPoint: CGPoint(x: selectionRect.minX, y: 0),
                        endPoint: CGPoint(x: selectionRect.maxX, y: 0)
                    )
                )
            }

            guard track.frameCount > 0, size.width > 1, size.height > 1 else { return }
            let columns = max(2, Int(size.width.rounded(.down)))
            let visibleEndProgress = min(1, visibleStartProgress + visibleFraction)
            let visibleStartFrame = max(0, min(track.frameCount - 1, Int((visibleStartProgress * Double(track.frameCount)).rounded(.down))))
            let visibleEndFrame = max(visibleStartFrame + 1, min(track.frameCount, Int((visibleEndProgress * Double(track.frameCount)).rounded(.up))))
            let framesPerColumn = Double(visibleEndFrame - visibleStartFrame) / Double(columns)
            let peaks = framesPerColumn <= 64
                ? track.visiblePeaks(startFrame: visibleStartFrame, endFrame: visibleEndFrame, columns: columns)
                : track.cachedPeaks(
                    startFrame: visibleStartFrame,
                    endFrame: visibleEndFrame,
                    columns: columns,
                    framesPerColumn: framesPerColumn
                )

            guard !peaks.isEmpty else { return }
            let peak = max(0.001, peaks.lazy.map(\.magnitude).max() ?? 1)
            let gain = min(5, CGFloat(0.84 / peak))
            let waveformColor = Design.SliceCanvas.waveform(colorScheme: colorScheme, isSelected: isSelected)
            let transientColor = Design.SliceCanvas.transient(colorScheme: colorScheme)
            let zeroCrossingColor = Design.SliceCanvas.zeroCrossing(colorScheme: colorScheme)
            var envelope = Path()
            var transientEnvelope = Path()
            var zeroCrossingTicks = Path()
            var previousMagnitude: Float?

            for column in 0..<columns {
                let columnPeak = peaks[min(column, peaks.count - 1)]
                let x = CGFloat(column) + 0.5
                let minimum = min(1, max(-1, CGFloat(columnPeak.minimum) * gain))
                let maximum = min(1, max(-1, CGFloat(columnPeak.maximum) * gain))
                var topY = midY - max(0, maximum) * midY
                var bottomY = midY - min(0, minimum) * midY
                if abs(bottomY - topY) < 1, maximum != 0 || minimum != 0 {
                    let y = (topY + bottomY) * 0.5
                    topY = max(0, y - 0.5)
                    bottomY = min(size.height, y + 0.5)
                }
                envelope.move(to: CGPoint(x: x, y: topY))
                envelope.addLine(to: CGPoint(x: x, y: bottomY))

                if let previousMagnitude {
                    let attack = max(0, CGFloat(columnPeak.magnitude - previousMagnitude) * gain)
                    if attack > 0.11 {
                        transientEnvelope.move(to: CGPoint(x: x, y: topY))
                        transientEnvelope.addLine(to: CGPoint(x: x, y: bottomY))
                    }
                }
                previousMagnitude = columnPeak.magnitude

                if columnPeak.zeroCrossings > 0, framesPerColumn <= 768 {
                    let density = min(1, columnPeak.zeroCrossingDensity * 24)
                    let tickHalfHeight = max(2, CGFloat(density) * 8)
                    zeroCrossingTicks.move(to: CGPoint(x: x, y: midY - tickHalfHeight))
                    zeroCrossingTicks.addLine(to: CGPoint(x: x, y: midY + tickHalfHeight))
                }
            }

            context.stroke(envelope, with: .color(waveformColor), lineWidth: 1)
            context.stroke(transientEnvelope, with: .color(transientColor), lineWidth: 1)
            context.stroke(zeroCrossingTicks, with: .color(zeroCrossingColor), lineWidth: 1)

            if let selection, track.frameCount > 0 {
                let startProgress = Double(selection.startFrame) / Double(track.frameCount)
                let endProgress = Double(selection.endFrame) / Double(track.frameCount)
                let startX = CGFloat((startProgress - visibleStartProgress) / visibleFraction) * size.width
                let endX = CGFloat((endProgress - visibleStartProgress) / visibleFraction) * size.width
                drawSelectionHandle(context: context, size: size, x: startX, isStart: true)
                drawSelectionHandle(context: context, size: size, x: endX, isStart: false)
            }

            drawPlayhead(context: context, size: size)

            context.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Design.SliceCanvas.border(colorScheme: colorScheme)), lineWidth: 1)
        }
        .clipShape(.rect(cornerRadius: Design.Radius.tile))
    }

    private func drawPlayhead(context: GraphicsContext, size: CGSize) {
        guard track.frameCount > 0 else { return }
        let progress = Double(playheadFrame) / Double(track.frameCount)
        let x = CGFloat((progress - visibleStartProgress) / visibleFraction) * size.width
        guard x >= -2, x <= size.width + 2 else { return }

        let playheadRect = CGRect(x: x.rounded(.down) - 1, y: 0, width: 4, height: size.height)
        context.fill(Path(playheadRect), with: .color(Design.SliceCanvas.playheadFill(colorScheme: colorScheme)))

        var playhead = Path()
        playhead.move(to: CGPoint(x: x, y: 0))
        playhead.addLine(to: CGPoint(x: x, y: size.height))
        context.stroke(playhead, with: .color(Design.SliceCanvas.playheadStroke(colorScheme: colorScheme)), lineWidth: 2)
    }

    private func drawSelectionHandle(context: GraphicsContext, size: CGSize, x: CGFloat, isStart: Bool) {
        let haloWidth: CGFloat = 13
        guard x >= -haloWidth, x <= size.width + haloWidth else { return }

        let haloRect = CGRect(x: x - haloWidth * 0.5, y: 0, width: haloWidth, height: size.height)
        context.fill(
            Path(haloRect),
            with: .linearGradient(
                Gradient(colors: isStart
                    ? [
                        Design.SliceCanvas.handleShadow(colorScheme: colorScheme),
                        Design.SliceCanvas.handleFill(colorScheme: colorScheme),
                        Color.clear
                    ]
                    : [
                        Color.clear,
                        Design.SliceCanvas.handleFill(colorScheme: colorScheme),
                        Design.SliceCanvas.handleShadow(colorScheme: colorScheme)
                    ]),
                startPoint: CGPoint(x: haloRect.minX, y: 0),
                endPoint: CGPoint(x: haloRect.maxX, y: 0)
            )
        )

        let gripWidth: CGFloat = 3.5
        let gripRect = CGRect(x: x - gripWidth * 0.5, y: 0, width: gripWidth, height: size.height)
        context.fill(Path(gripRect), with: .color(Design.SliceCanvas.gripFill(colorScheme: colorScheme)))
        context.stroke(Path(gripRect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Design.SliceCanvas.gripStroke(colorScheme: colorScheme)), lineWidth: 1)

        let capWidth: CGFloat = 11
        let capHeight: CGFloat = 5
        for y in [CGFloat(0), max(0, size.height - capHeight)] {
            let capRect = CGRect(x: x - capWidth * 0.5, y: y, width: capWidth, height: capHeight)
            context.fill(Path(capRect), with: .color(Design.SliceCanvas.capFill(colorScheme: colorScheme)))
            context.stroke(Path(capRect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Design.SliceCanvas.capStroke(colorScheme: colorScheme)), lineWidth: 1)
        }
    }
}

private struct WaveformScrollEvent {
    var deltaX: CGFloat
    var deltaY: CGFloat
    var locationX: CGFloat
}

private struct WaveformSliceCursorView: NSViewRepresentable {
    var trackFrameCount: Int
    var selection: WaveformFrameSelection?
    var visibleStartProgress: Double
    var visibleFraction: Double

    func makeNSView(context: Context) -> CursorTrackingView {
        let view = CursorTrackingView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: CursorTrackingView, context: Context) {
        nsView.trackFrameCount = trackFrameCount
        nsView.selection = selection
        nsView.visibleStartProgress = visibleStartProgress
        nsView.visibleFraction = visibleFraction
    }

    final class CursorTrackingView: NSView {
        var trackFrameCount = 0
        var selection: WaveformFrameSelection?
        var visibleStartProgress = 0.0
        var visibleFraction = 1.0

        private var monitor: Any?
        private var wasInside = false

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                let location = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(location) {
                    self.wasInside = true
                    self.cursor(at: location.x).set()
                } else if self.wasInside {
                    self.wasInside = false
                    NSCursor.arrow.set()
                }
                return event
            }
        }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func cursor(at x: CGFloat) -> NSCursor {
            switch selectionHit(at: x, width: bounds.width) {
                case .startBoundary, .endBoundary:
                    return .resizeLeftRight
                case .body:
                    return .openHand
                case nil:
                    return .arrow
            }
        }

        private func selectionHit(at x: CGFloat, width: CGFloat) -> WaveformSelectionHit? {
            guard width > 0,
                  trackFrameCount > 0,
                  let selection
            else { return nil }

            let startX = selectionBoundaryX(frame: selection.startFrame, width: width)
            let endX = selectionBoundaryX(frame: selection.endFrame, width: width)
            let startDistance = abs(x - startX)
            let endDistance = abs(x - endX)
            let handleHitWidth: CGFloat = 10
            if min(startDistance, endDistance) <= handleHitWidth {
                return startDistance <= endDistance ? .startBoundary : .endBoundary
            }

            let leftX = min(startX, endX)
            let rightX = max(startX, endX)
            return x >= leftX && x <= rightX ? .body : nil
        }

        private func selectionBoundaryX(frame: Int, width: CGFloat) -> CGFloat {
            let progress = Double(frame) / Double(max(1, trackFrameCount))
            return CGFloat((progress - visibleStartProgress) / max(visibleFraction, 0.000_001)) * width
        }
    }
}

private struct WaveformScrollWheelView: NSViewRepresentable {
    var onScroll: (WaveformScrollEvent) -> Void

    func makeNSView(context: Context) -> ScrollCatcherView {
        let view = ScrollCatcherView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: ScrollCatcherView, context: Context) {
        nsView.onScroll = onScroll
    }

    final class ScrollCatcherView: NSView {
        var onScroll: ((WaveformScrollEvent) -> Void)?
        private var monitor: Any?

        override var acceptsFirstResponder: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                let location = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(location) else { return event }
                self.onScroll?(WaveformScrollEvent(
                    deltaX: event.scrollingDeltaX,
                    deltaY: event.scrollingDeltaY,
                    locationX: location.x
                ))
                return nil
            }
        }
    }
}

private struct WaveformKeyboardView: NSViewRepresentable {
    var onKeyDown: (NSEvent) -> Bool

    func makeNSView(context: Context) -> KeyCatcherView {
        let view = KeyCatcherView()
        view.onKeyDown = onKeyDown
        return view
    }

    func updateNSView(_ nsView: KeyCatcherView, context: Context) {
        nsView.onKeyDown = onKeyDown
    }

    final class KeyCatcherView: NSView {
        var onKeyDown: ((NSEvent) -> Bool)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self,
                      event.window === self.window,
                      self.window?.title == "Audio Slice Editor"
                else { return event }
                return self.onKeyDown?(event) == true ? nil : event
            }
        }
    }
}

@discardableResult
private func loadSliceEditorDroppedFileURLs(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) -> Bool {
    let acceptedProviders = providers.filter { provider in
        provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
            || provider.hasItemConformingToTypeIdentifier(UTType.url.identifier)
            || provider.sliceEditorAudioRepresentationTypeIdentifier != nil
    }
    guard !acceptedProviders.isEmpty else { return false }

    let group = DispatchGroup()
    let collector = SliceEditorDroppedFileURLCollector()

    for provider in acceptedProviders {
        group.enter()
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                guard let url = sliceEditorDroppedURL(from: item), url.isFileURL else { return }
                collector.append(url)
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                defer { group.leave() }
                guard let url = sliceEditorDroppedURL(from: item), url.isFileURL else { return }
                collector.append(url)
            }
        } else if let typeIdentifier = provider.sliceEditorAudioRepresentationTypeIdentifier {
            let providerBox = SliceEditorDroppedItemProvider(provider)
            providerBox.provider.loadInPlaceFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _, _ in
                if let url,
                   let copiedURL = sliceEditorCopyCoordinatedDroppedTemporaryFile(url, typeIdentifier: typeIdentifier),
                   validateSliceEditorDroppedAudioFile(copiedURL) {
                    collector.append(copiedURL)
                    group.leave()
                    return
                }

                providerBox.provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                    if let url,
                       let copiedURL = sliceEditorCopyDroppedTemporaryFile(url, typeIdentifier: typeIdentifier),
                       validateSliceEditorDroppedAudioFile(copiedURL) {
                        collector.append(copiedURL)
                        group.leave()
                        return
                    }

                    providerBox.provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                        if let data,
                           let writtenURL = sliceEditorWriteDroppedTemporaryData(data, typeIdentifier: typeIdentifier),
                           validateSliceEditorDroppedAudioFile(writtenURL) {
                            collector.append(writtenURL)
                            group.leave()
                            return
                        }

                        providerBox.provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                            defer { group.leave() }
                            if let url = sliceEditorDroppedURL(from: item),
                               url.isFileURL,
                               let copiedURL = sliceEditorCopyCoordinatedDroppedTemporaryFile(url, typeIdentifier: typeIdentifier),
                               validateSliceEditorDroppedAudioFile(copiedURL) {
                                collector.append(copiedURL)
                                return
                            }
                            if let data = item as? Data,
                               let writtenURL = sliceEditorWriteDroppedTemporaryData(data, typeIdentifier: typeIdentifier),
                               validateSliceEditorDroppedAudioFile(writtenURL) {
                                collector.append(writtenURL)
                            }
                        }
                    }
                }
            }
        } else {
            group.leave()
        }
    }

    group.notify(queue: .main) {
        let urls = collector.snapshot()
        Task { @MainActor in
            completion(urls)
        }
    }

    return true
}

private func sliceEditorDroppedURL(from item: NSSecureCoding?) -> URL? {
    if let itemURL = item as? URL {
        return itemURL
    }
    if let data = item as? Data {
        return URL(dataRepresentation: data, relativeTo: nil)
    }
    if let string = item as? String {
        return URL(string: string)
    }
    if let string = item as? NSString {
        return URL(string: string as String)
    }
    return nil
}

private func sliceEditorCopyCoordinatedDroppedTemporaryFile(_ url: URL, typeIdentifier: String) -> URL? {
    var copiedURL: URL?
    var coordinationError: NSError?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readableURL in
        copiedURL = sliceEditorCopyDroppedTemporaryFile(readableURL, typeIdentifier: typeIdentifier)
    }
    return coordinationError == nil ? copiedURL : nil
}

private func sliceEditorCopyDroppedTemporaryFile(_ url: URL, typeIdentifier: String) -> URL? {
    let typeExtension = UTType(typeIdentifier)?.preferredFilenameExtension
    let pathExtension = url.pathExtension.isEmpty ? (typeExtension ?? "audio") : url.pathExtension
    let destination = FileManager.default.temporaryDirectory
        .appendingPathComponent("PaulincheSliceDrop-\(UUID().uuidString)")
        .appendingPathExtension(pathExtension)
    do {
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    } catch {
        return nil
    }
}

private func sliceEditorWriteDroppedTemporaryData(_ data: Data, typeIdentifier: String) -> URL? {
    let destination = FileManager.default.temporaryDirectory
        .appendingPathComponent("PaulincheSliceDrop-\(UUID().uuidString)")
        .appendingPathExtension(sliceEditorPreferredAudioExtension(for: typeIdentifier))
    do {
        try data.write(to: destination, options: .atomic)
        return destination
    } catch {
        return nil
    }
}

private func validateSliceEditorDroppedAudioFile(_ url: URL) -> Bool {
    guard SupportedAudioSampleFile.isImportableAudioSample(url) else {
        try? FileManager.default.removeItem(at: url)
        return false
    }
    return true
}

private func sliceEditorPreferredAudioExtension(for typeIdentifier: String) -> String {
    if let preferred = UTType(typeIdentifier)?.preferredFilenameExtension {
        return preferred
    }
    let lowercasedIdentifier = typeIdentifier.lowercased()
    if lowercasedIdentifier.contains("wave") || lowercasedIdentifier.contains("wav") {
        return "wav"
    }
    if lowercasedIdentifier.contains("aiff") || lowercasedIdentifier.contains("aif") {
        return "aiff"
    }
    if lowercasedIdentifier.contains("mpeg") || lowercasedIdentifier.contains("mp3") {
        return "mp3"
    }
    if lowercasedIdentifier.contains("coreaudio") || lowercasedIdentifier.contains("caf") {
        return "caf"
    }
    return "audio"
}

private final class SliceEditorDroppedItemProvider: @unchecked Sendable {
    let provider: NSItemProvider

    init(_ provider: NSItemProvider) {
        self.provider = provider
    }
}

private final class SliceEditorDroppedFileURLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    func append(_ url: URL) {
        lock.lock()
        urls.append(url)
        lock.unlock()
    }

    func snapshot() -> [URL] {
        lock.lock()
        defer { lock.unlock() }
        return urls
    }
}

private extension NSItemProvider {
    var sliceEditorAudioRepresentationTypeIdentifier: String? {
        registeredTypeIdentifiers.first { identifier in
            if UTType(identifier)?.conforms(to: .audio) == true {
                return true
            }
            let lowercasedIdentifier = identifier.lowercased()
            return lowercasedIdentifier.contains("wave")
                || lowercasedIdentifier.contains("wav")
                || lowercasedIdentifier.contains("aiff")
                || lowercasedIdentifier.contains("aif")
                || lowercasedIdentifier.contains("mpeg")
                || lowercasedIdentifier.contains("mp3")
                || lowercasedIdentifier.contains("coreaudio")
                || lowercasedIdentifier.contains("caf")
        }
    }
}
