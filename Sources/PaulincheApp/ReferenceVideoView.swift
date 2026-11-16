import AVKit
import SwiftUI
import PaulincheCore

struct ReferenceVideoView: View {
    let model: PaulincheAppModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: Design.Spacing.md) {
            HStack(spacing: Design.Spacing.sm) {
                Label(model.referenceVideo.attachment?.url.lastPathComponent ?? VideoStrings.text("Reference Video"), systemImage: "film")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: Design.Spacing.sm)
                Button(VideoStrings.text("Choose Video…")) { model.chooseReferenceVideo() }
                Button(VideoStrings.text("Remove")) { model.removeReferenceVideo() }
                    .disabled(model.referenceVideo.attachment == nil)
            }

            ReferenceVideoCanvas(video: model.referenceVideo)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: Design.Radius.panel))

            ReferenceVideoStartControls(model: model)

            EditorCard(title: VideoStrings.text("Synchronization")) {
                HStack(spacing: Design.Spacing.md) {
                    Button { model.performTransportCommand(.transportRunFromStart) } label: {
                        Image(systemName: "backward.end.fill")
                    }
                    .help(VideoStrings.text("Run From Start"))
                    .accessibilityLabel(VideoStrings.text("Run From Start"))
                    Button { model.performTransportCommand(.transportRestartPosition) } label: {
                        Image(systemName: model.playback.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .help(VideoStrings.text("Play from Cursor / Pause"))
                    .accessibilityLabel(VideoStrings.text("Play from Cursor / Pause"))
                    Button { model.performTransportCommand(.transportStop) } label: {
                        Image(systemName: "stop.fill")
                    }
                    .help(VideoStrings.text("Stop"))
                    .accessibilityLabel(VideoStrings.text("Stop"))
                    Spacer(minLength: 0)
                    ReferenceVideoTimeDisplay(video: model.referenceVideo)
                }
                HStack(spacing: Design.Spacing.sm) {
                    Text(VideoStrings.text("Video offset (seconds)"))
                    Spacer(minLength: Design.Spacing.sm)
                    TextField(VideoStrings.text("Video offset (seconds)"), value: Binding(
                        get: { model.referenceVideo.attachment?.offsetSeconds ?? 0 },
                        set: { model.setReferenceVideoOffset($0) }
                    ), format: .number.precision(.fractionLength(3)))
                    .font(Design.Typography.value)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 110)
                    .disabled(model.referenceVideo.attachment == nil)
                    Button(VideoStrings.text("Reset")) { model.setReferenceVideoOffset(0) }
                        .disabled(model.referenceVideo.attachment == nil)
                }
                Text(VideoStrings.text("Positive offset skips the video lead-in; negative offset delays the video. The music transport controls playback. Video audio is muted."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Design.Spacing.md)
        .frame(minWidth: 620, minHeight: 680)
        .background(Color(nsColor: .windowBackgroundColor))
        .contentShape(Rectangle())
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: Design.Radius.panel)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self, isEnabled: true) { urls, _ in
            model.acceptReferenceVideoDrop(urls)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
                case .entering, .active: isDropTargeted = true
                default: isDropTargeted = false
            }
        }
    }
}

private struct ReferenceVideoStartControls: View {
    let model: PaulincheAppModel

    var body: some View {
        let video = model.referenceVideo
        let selection = video.startSelection
        EditorCard(title: VideoStrings.text("Song Zero in Video")) {
            if selection.isActive {
                ReferenceVideoStartPicker(model: model)
            } else {
                HStack(spacing: Design.Spacing.md) {
                    Text(ReferenceVideoTimeDisplay.timecode(selection.zeroSeconds))
                        .font(Design.Typography.value)
                        .monospacedDigit()
                    Spacer(minLength: 0)
                    Button(VideoStrings.text("Choose Start…")) { model.chooseReferenceVideoStart() }
                        .disabled(!video.canChooseStart)
                    Button(VideoStrings.text("Reset Start")) { model.resetReferenceVideoStart() }
                        .disabled(!video.canChooseStart || selection.zeroSeconds == 0)
                }
            }
            if let message = selection.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Design.Accent.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else if selection.isSaved {
                Text(VideoStrings.text("Start saved next to the video. Copy both files together."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ReferenceVideoStartPicker: View {
    let model: PaulincheAppModel

    var body: some View {
        let video = model.referenceVideo
        let selection = video.startSelection
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Slider(value: Binding(
                get: { selection.seconds },
                set: { model.seekReferenceVideoPreview(to: $0, precise: false) }
            ), in: 0...max(0.001, video.duration), onEditingChanged: { editing in
                if !editing { model.seekReferenceVideoPreview(to: selection.seconds) }
            }) {
                Text(VideoStrings.text("Source position"))
            }
            HStack(spacing: Design.Spacing.sm) {
                Button { model.stepReferenceVideoPreview(seconds: -1) } label: {
                    Image(systemName: "gobackward")
                }
                .help(VideoStrings.text("Back one second"))
                .accessibilityLabel(VideoStrings.text("Back one second"))
                Button { model.toggleReferenceVideoPreview() } label: {
                    Label(VideoStrings.text("Preview"), systemImage: selection.isPlaying ? "pause.fill" : "play.fill")
                }
                Button { model.stepReferenceVideoPreview(seconds: 1) } label: {
                    Image(systemName: "goforward")
                }
                .help(VideoStrings.text("Forward one second"))
                .accessibilityLabel(VideoStrings.text("Forward one second"))
                Spacer(minLength: Design.Spacing.sm)
                TextField(VideoStrings.text("Source position (seconds)"), value: Binding(
                    get: { selection.seconds },
                    set: { model.seekReferenceVideoPreview(to: $0) }
                ), format: .number.precision(.fractionLength(3)))
                .font(Design.Typography.value)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
                Text(VideoStrings.text("Seconds"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: Design.Spacing.sm) {
                Text(VideoStrings.text("Set Zero or play the song to save this start. Cancel keeps the previous start."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Design.Spacing.sm)
                Button(VideoStrings.text("Cancel")) { model.cancelReferenceVideoStart() }
                Button(VideoStrings.text("Set Zero")) { model.saveReferenceVideoStart() }
                    .disabled(selection.seconds >= video.duration)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct ReferenceVideoCanvas: View {
    let video: ReferenceVideoController

    var body: some View {
        ZStack {
            Color.black
            if video.attachment != nil, video.errorMessage == nil {
                ReferenceVideoPlayerView(player: video.player)
            }
            if video.isLoading {
                ProgressView(VideoStrings.text("Loading video…"))
                    .padding(Design.Spacing.lg)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Design.Radius.panel))
            } else if let error = video.errorMessage {
                ContentUnavailableView {
                    Label(VideoStrings.text("Video Unavailable"), systemImage: "film")
                } description: {
                    Text(error)
                    Text(VideoStrings.text("Choose the video again to relink a moved or missing file."))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial)
            } else if video.attachment == nil {
                ContentUnavailableView(VideoStrings.text("No Reference Video"), systemImage: "film", description: Text(VideoStrings.text("Choose an intro video, then use the music transport to score its scenes.")))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.regularMaterial)
            }
        }
    }
}

private struct ReferenceVideoTimeDisplay: View {
    let video: ReferenceVideoController

    var body: some View {
        HStack(spacing: Design.Spacing.md) {
            Text("\(VideoStrings.text("Song")) \(Self.timecode(video.songSeconds))")
            Text("\(VideoStrings.text("Video")) \(Self.timecode(video.startSelection.isActive ? video.startSelection.seconds : video.attachment?.videoTime(songSeconds: video.songSeconds, duration: video.duration, zeroSeconds: video.startSelection.zeroSeconds) ?? 0)) / \(Self.timecode(video.duration))")
        }
        .font(Design.Typography.valueCompact)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }

    static func timecode(_ seconds: Double) -> String {
        let milliseconds = Int(max(0, seconds.isFinite ? seconds : 0) * 1_000)
        return String(format: "%02d:%02d.%03d", milliseconds / 60_000, (milliseconds / 1_000) % 60, milliseconds % 1_000)
    }
}

/// AVPlayerView keeps aspect ratio and supplies the native video surface, while
/// controls stay on the shared music command path rather than AVKit transport.
private struct ReferenceVideoPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player = nil
    }
}
