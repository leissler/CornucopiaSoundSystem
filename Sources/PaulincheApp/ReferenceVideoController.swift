import AppKit
import AVFoundation
import Observation
import PaulincheCore
import PaulincheEngine
import PaulincheIO

@MainActor
@Observable
final class ReferenceVideoController {
    let player = AVPlayer()
    let startSelection = ReferenceVideoStartSelection()
    private(set) var isSeeking = false
    private(set) var attachment: ReferenceVideoAttachment?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var duration: Double = 0
    private(set) var songSeconds: Double = 0
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var scopedURL: URL?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var desiredSongSeconds: Double = 0
    @ObservationIgnored private var desiredPlaying = false
    @ObservationIgnored private var lastSynchronizationTime = ContinuousClock.now
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var previewUsesPreciseSeek = true
    @ObservationIgnored private var needsSeek = false
    @ObservationIgnored private var lastCorrection = ContinuousClock.now
    @ObservationIgnored private var timeline: [PlaybackTimelineEntry] = []
    @ObservationIgnored private var timelineIsStale = true
    @ObservationIgnored private var cachedPosition: PlaybackPosition?
    @ObservationIgnored private var cachedSongTime: Double = 0
    @ObservationIgnored private(set) var seekCount = 0
    @ObservationIgnored private(set) var rateChangeCount = 0

    init() {
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
        player.actionAtItemEnd = .pause
    }

    func invalidateTimeline() { timelineIsStale = true; cachedPosition = nil }

    func songTime(song: PaulincheSong, position: PlaybackPosition) -> Double {
        if cachedPosition == position { return cachedSongTime }
        if timelineIsStale {
            timeline = PlaybackTimelineBuilder.build(song: song, maxSeconds: 3_600, sampleRate: 44_100)
            timelineIsStale = false
        }
        if let entry = timeline.first(where: { $0.order == position.order && $0.row == position.row }) {
            cachedPosition = position
            cachedSongTime = entry.startTime
            return cachedSongTime
        }
        // A manually selected row may be unreachable through the song's Bxx/Dxx
        // flow. Give that editing position a deterministic linear preview time.
        cachedPosition = position
        cachedSongTime = PlaybackTimelineBuilder.build(
            song: song, maxSeconds: 3_600, sampleRate: 44_100, followsPatternFlow: false
        ).first { $0.order == position.order && $0.row == position.row }?.startTime ?? 0
        return cachedSongTime
    }

    func restore(_ value: ReferenceVideoAttachment?) {
        remove()
        guard var value else { return }
        value = ReferenceVideoAttachment(url: value.url, bookmark: value.bookmark, offsetSeconds: value.offsetSeconds)
        attachment = value
        isLoading = true
        let token = generation
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                var url = value.url
                if let bookmark = value.bookmark {
                    var stale = false
                    if let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], bookmarkDataIsStale: &stale) {
                        url = resolved
                        if stale {
                            self.attachment?.bookmark = try? url.bookmarkData(options: [.withSecurityScope])
                        }
                        self.attachment?.url = url
                    }
                }
                if url.startAccessingSecurityScopedResource() { self.scopedURL = url }
                guard FileManager.default.fileExists(atPath: url.path) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let asset = AVURLAsset(url: url)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                let assetDuration = try await asset.load(.duration).seconds
                guard !Task.isCancelled, self.generation == token else { return }
                guard !tracks.isEmpty, assetDuration.isFinite, assetDuration > 0 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                self.duration = assetDuration
                do {
                    let savedZero = try ReferenceVideoCueStore.load(for: url, duration: assetDuration)
                    self.startSelection.restore(zeroSeconds: savedZero ?? 0, isSaved: savedZero != nil)
                } catch {
                    self.startSelection.report(error)
                }
                let item = AVPlayerItem(asset: asset)
                self.player.replaceCurrentItem(with: item)
                // Asset metadata loading and player-item readiness are separate.
                for _ in 0..<500 {
                    guard !Task.isCancelled, self.generation == token else { return }
                    if item.status == .failed { throw item.error ?? CocoaError(.fileReadCorruptFile) }
                    if item.status == .readyToPlay {
                        self.isLoading = false
                        self.applyDesiredState(force: true)
                        return
                    }
                    try await Task.sleep(for: .milliseconds(20))
                }
                throw CocoaError(.fileReadUnknown)
            } catch {
                guard !Task.isCancelled, self.generation == token else { return }
                self.isLoading = false
                self.errorMessage = error.localizedDescription
                self.player.pause()
            }
        }
    }

    func attach(url: URL) {
        restore(ReferenceVideoAttachment(url: url, bookmark: try? url.bookmarkData(options: [.withSecurityScope])))
    }

    func remove() {
        loadTask?.cancel()
        loadTask = nil
        previewTask?.cancel()
        previewTask = nil
        startSelection.finish()
        startSelection.restore(zeroSeconds: 0, isSaved: false)
        startSelection.setPosition(0)
        generation = UUID()
        player.pause()
        player.replaceCurrentItem(with: nil)
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = nil
        attachment = nil
        isLoading = false
        errorMessage = nil
        duration = 0
        isSeeking = false
        needsSeek = false
        desiredPlaying = false
        desiredSongSeconds = 0
        lastSynchronizationTime = .now
        songSeconds = 0
        seekCount = 0
        rateChangeCount = 0
    }

    func setOffset(_ seconds: Double) {
        guard let attachment else { return }
        self.attachment = ReferenceVideoAttachment(url: attachment.url, bookmark: attachment.bookmark, offsetSeconds: seconds)
        applyDesiredState(force: true)
    }

    var canChooseStart: Bool {
        attachment != nil && !isLoading && errorMessage == nil && duration > 0
    }

    func beginStartSelection() {
        guard canChooseStart else { return }
        player.pause()
        startSelection.begin(at: clampedSourceTime(player.currentTime().seconds))
        previewUsesPreciseSeek = true
        previewTask?.cancel()
        previewTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.startSelection.isActive else { return }
                if self.startSelection.isPlaying, !self.isSeeking {
                    self.startSelection.setPosition(self.clampedSourceTime(self.player.currentTime().seconds))
                    if self.startSelection.seconds >= self.duration {
                        self.startSelection.setPlaying(false)
                    }
                }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    func seekPreview(to seconds: Double, precise: Bool = true) {
        guard startSelection.isActive else { return }
        player.pause()
        startSelection.setPlaying(false)
        startSelection.setPosition(clampedSourceTime(seconds))
        previewUsesPreciseSeek = precise
        applyDesiredState(force: true)
    }

    func stepPreview(seconds: Double) {
        seekPreview(to: startSelection.seconds + seconds)
    }

    func togglePreviewPlayback() {
        guard startSelection.isActive else { return }
        if startSelection.isPlaying {
            player.pause()
            startSelection.setPlaying(false)
            startSelection.setPosition(clampedSourceTime(player.currentTime().seconds))
        } else {
            startSelection.setPlaying(true)
            applyDesiredState()
        }
    }

    func cancelStartSelection() {
        previewTask?.cancel()
        previewTask = nil
        startSelection.finish()
        player.pause()
        applyDesiredState(force: true)
    }

    @discardableResult
    func savePreviewAsZero() -> Bool {
        guard startSelection.isActive else { return false }
        // The selected target is authoritative while a compressed-video seek
        // is pending. currentTime still refers to the previously decoded image.
        let seconds = clampedSourceTime(startSelection.isPlaying && !isSeeking
            ? player.currentTime().seconds : startSelection.seconds)
        player.pause()
        startSelection.setPlaying(false)
        return saveZero(seconds)
    }

    @discardableResult
    func resetZero() -> Bool { saveZero(0) }

    private func saveZero(_ seconds: Double) -> Bool {
        guard canChooseStart, let attachment else { return false }
        do {
            try ReferenceVideoCueStore.save(zeroSeconds: seconds, for: attachment.url, duration: duration)
            startSelection.restore(zeroSeconds: seconds, isSaved: true)
            cancelStartSelection()
            return true
        } catch {
            startSelection.report(error)
            return false
        }
    }

    private func clampedSourceTime(_ seconds: Double) -> Double {
        min(duration, max(0, seconds.isFinite ? seconds : 0))
    }

    func pause() {
        if startSelection.isActive, startSelection.isPlaying {
            togglePreviewPlayback()
            return
        }
        synchronize(songSeconds: desiredSongSeconds, playing: false)
    }

    func synchronize(songSeconds: Double, playing: Bool) {
        if playing, startSelection.isActive {
            guard savePreviewAsZero() else { return }
        }
        let newTime = max(0, songSeconds)
        // Compare against elapsed host time, not the previous UI poll. A late
        // telemetry update still describes uninterrupted audio playback.
        if playing != desiredPlaying || abs(newTime - estimatedSongTime) > 0.15
            || (playing && newTime < desiredSongSeconds - 0.001) {
            needsSeek = true
        }
        desiredSongSeconds = newTime
        desiredPlaying = playing
        lastSynchronizationTime = .now
        if abs(self.songSeconds - desiredSongSeconds) >= 0.05 || !playing {
            if self.songSeconds != desiredSongSeconds { self.songSeconds = desiredSongSeconds }
        }
        applyDesiredState()
    }

    private var estimatedSongTime: Double {
        guard desiredPlaying else { return desiredSongSeconds }
        let elapsed = lastSynchronizationTime.duration(to: .now).components
        return desiredSongSeconds + Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
    }

    private func startPlayer(at seconds: Double) {
        rateChangeCount += 1
        PaulinchePerformanceDiagnostics.record("ReferenceVideoRateChange", nanoseconds: 0)
        // Anchor once to the host clock after a transport seek. Decoding and
        // frame presentation then run independently of main-actor polling.
        player.setRate(1, time: CMTime(seconds: seconds, preferredTimescale: 60_000),
                       atHostTime: CMClockGetTime(CMClockGetHostTimeClock()))
    }

    private func applyDesiredState(force: Bool = false) {
        if force { needsSeek = true }
        PaulinchePerformanceDiagnostics.measure("ReferenceVideoSync") {
            guard let attachment, let item = player.currentItem else { return }
            if item.status == .failed {
                errorMessage = item.error?.localizedDescription ?? VideoStrings.text("Video playback failed")
                player.pause()
                return
            }
            guard item.status == .readyToPlay, !isLoading else { return }
            let selectingStart = startSelection.isActive
            if selectingStart, startSelection.isPlaying {
                if !isSeeking, player.rate == 0 { player.play() }
                return
            }
            let zero = startSelection.zeroSeconds
            let time = estimatedSongTime
            let rawTime = zero + time + attachment.offsetSeconds
            let target = selectingStart ? startSelection.seconds
                : attachment.videoTime(songSeconds: time, duration: duration, zeroSeconds: zero)
            let shouldPlay = !selectingStart && desiredPlaying && rawTime >= zero && rawTime < duration
            if !shouldPlay { player.pause() }
            guard !isSeeking else { return }
            let difference = target - player.currentTime().seconds
            let drift = abs(difference)
            let canCorrect = lastCorrection.duration(to: .now) > .milliseconds(500)
            let driftThreshold = selectingStart && !previewUsesPreciseSeek ? 0.10 : (shouldPlay ? 0.20 : 0.001)
            if needsSeek || (drift > driftThreshold && (!shouldPlay || canCorrect)) {
                isSeeking = true
                seekCount += 1
                PaulinchePerformanceDiagnostics.record("ReferenceVideoSeek", nanoseconds: 0)
                needsSeek = false
                lastCorrection = .now
                let token = generation
                // Compressed formats decode forward from a random-access frame.
                // Running corrections allow a small landing window; native player
                // timing interpolates between updates. Stopped edits request the
                // exact decoded picture, with only one seek in flight at a time.
                let tolerant = shouldPlay || (selectingStart && !previewUsesPreciseSeek)
                let tolerance = tolerant ? CMTime(seconds: 0.08, preferredTimescale: 60_000) : .zero
                player.seek(to: CMTime(seconds: target, preferredTimescale: 60_000), toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        self.isSeeking = false
                        if self.startSelection.isActive {
                            if !self.needsSeek {
                                self.startSelection.setPosition(self.clampedSourceTime(self.player.currentTime().seconds))
                            }
                        } else {
                            let zero = self.startSelection.zeroSeconds
                            let time = zero + self.estimatedSongTime + (self.attachment?.offsetSeconds ?? 0)
                            if !self.needsSeek, self.desiredPlaying, time >= zero, time < self.duration {
                                self.startPlayer(at: time)
                            }
                        }
                        self.applyDesiredState()
                    }
                }
            } else if shouldPlay {
                // Audio-buffer quantization and UI scheduling jitter are not
                // clock drift. Repeated speed nudges spoil video frame cadence.
                if player.rate != 1 { startPlayer(at: target) }
            }
        }
    }
}

enum VideoStrings {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "Video", bundle: .module, value: key, comment: "")
    }
}
