import PaulincheCore
import SwiftUI

/// The editable beacon layer for `AuditionableWaveformView`: draggable region
/// (start/end) and loop handles laid over the waveform. The area outside the
/// active region renders dimmed — it neither plays nor survives a trim.
/// Positioned via a GeometryReader so it fills the waveform's frame. Consumers
/// that don't edit samples simply omit `beacons`.
struct WaveformBeaconOverlay: View {
    var frames: [Float]
    var beacons: AuditionableWaveformView.Beacons

    @State private var editingBeacon: WaveformHandleKind?

    var body: some View {
        GeometryReader { proxy in
            let frameCount = max(1, frames.count)
            if frames.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "waveform.badge.plus")
                        .font(.system(size: 24, weight: .semibold))
                    Text("Drop audio here")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let width = max(1, proxy.size.width)
                let height = max(1, proxy.size.height)
                ZStack {
                    regionShade(width: width, frameCount: frameCount)
                    handle(kind: .startOffset, x: x(for: beacons.displayedStartOffset, width: width, frameCount: frameCount), width: width, height: height, frameCount: frameCount)
                    handle(kind: .end, x: x(for: beacons.displayedEnd, width: width, frameCount: frameCount), width: width, height: height, frameCount: frameCount)
                    if beacons.displayedLoopEnabled {
                        handle(kind: .loopStart, x: x(for: beacons.displayedLoopStart, width: width, frameCount: frameCount), width: width, height: height, frameCount: frameCount)
                        handle(kind: .loopEnd, x: x(for: beacons.displayedLoopEnd, width: width, frameCount: frameCount), width: width, height: height, frameCount: frameCount)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func regionShade(width: CGFloat, frameCount: Int) -> some View {
        let startX = x(for: beacons.displayedStartOffset, width: width, frameCount: frameCount)
        let endX = x(for: beacons.displayedEnd, width: width, frameCount: frameCount)
        HStack(spacing: 0) {
            Rectangle()
                .fill(.black.opacity(0.32))
                .frame(width: max(0, startX))
            Spacer(minLength: 0)
                .frame(width: max(0, endX - startX))
            Rectangle()
                .fill(.black.opacity(0.32))
                .frame(width: max(0, width - endX))
        }
    }

    private func handle(kind: WaveformHandleKind, x: CGFloat, width: CGFloat, height: CGFloat, frameCount: Int) -> some View {
        Rectangle()
            .fill(kind.color)
            .frame(width: kind.width)
            .overlay(alignment: .top) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(kind.color)
                    .offset(y: -9)
            }
            .overlay {
                RightClickCatcher { editingBeacon = kind }
                    .frame(width: 18)
                    .help("Right-click to enter an exact frame")
            }
            .popover(isPresented: Binding(
                get: { editingBeacon == kind },
                set: { if !$0 { editingBeacon = nil } }
            ), arrowEdge: .top) {
                beaconEditor(for: kind, frameCount: frameCount)
            }
            .position(x: x, y: height * 0.5)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard update(kind: kind, x: value.location.x, width: width, frameCount: frameCount) else { return }
                        commit(kind: kind)
                    }
                    .onEnded { _ in
                        commit(kind: kind)
                    }
            )
    }

    private func commit(kind: WaveformHandleKind) {
        switch kind {
            case .startOffset:
                beacons.changedStartOffset()
            case .end:
                beacons.changedEnd()
            case .loopStart, .loopEnd:
                beacons.changedLoop()
        }
    }

    private func update(kind: WaveformHandleKind, x: CGFloat, width: CGFloat, frameCount: Int) -> Bool {
        let rawFrame = frame(for: x, width: width, frameCount: frameCount)
        let frame = adjustedFrame(rawFrame, for: kind, frameCount: frameCount)
        switch kind {
            case .startOffset:
                let previous = beacons.startOffset.wrappedValue
                beacons.startOffset.wrappedValue = min(max(0, frame), max(0, min(frameCount - 1, beacons.end.wrappedValue - 1)))
                return beacons.startOffset.wrappedValue != previous
            case .end:
                let previous = beacons.end.wrappedValue
                beacons.end.wrappedValue = min(max(beacons.startOffset.wrappedValue + 1, frame), frameCount)
                return beacons.end.wrappedValue != previous
            case .loopStart:
                let previous = beacons.loopStart.wrappedValue
                beacons.loopStart.wrappedValue = min(max(0, frame), max(0, beacons.loopEnd.wrappedValue - 1))
                return beacons.loopStart.wrappedValue != previous
            case .loopEnd:
                let previous = beacons.loopEnd.wrappedValue
                beacons.loopEnd.wrappedValue = min(max(beacons.loopStart.wrappedValue + 1, frame), frameCount)
                return beacons.loopEnd.wrappedValue != previous
        }
    }

    private func adjustedFrame(_ frame: Int, for kind: WaveformHandleKind, frameCount: Int) -> Int {
        guard beacons.snapLoopDragToZeroCrossings, kind.isLoop else { return frame }
        switch kind {
            case .loopStart:
                return SampleLoopZeroCrossingSnapper.snappedFrame(
                    frame,
                    in: frames,
                    allowedRange: 0...max(0, beacons.loopEnd.wrappedValue - 1)
                )
            case .loopEnd:
                return SampleLoopZeroCrossingSnapper.snappedFrame(
                    frame,
                    in: frames,
                    allowedRange: min(frameCount, beacons.loopStart.wrappedValue + 1)...frameCount
                )
            case .startOffset, .end:
                return frame
        }
    }

    private func x(for frame: Int, width: CGFloat, frameCount: Int) -> CGFloat {
        CGFloat(min(max(0, frame), frameCount)) / CGFloat(max(1, frameCount)) * width
    }

    private func frame(for x: CGFloat, width: CGFloat, frameCount: Int) -> Int {
        Int((min(max(0, x), width) / width * CGFloat(frameCount)).rounded())
    }

    @ViewBuilder
    private func beaconEditor(for kind: WaveformHandleKind, frameCount: Int) -> some View {
        switch kind {
            case .startOffset:
                BeaconValuePopover(
                    title: "Start", accent: kind.color, value: beacons.startOffset,
                    range: 0...max(0, min(frameCount - 1, beacons.end.wrappedValue - 1)), onCommit: beacons.changedStartOffset
                )
            case .end:
                BeaconValuePopover(
                    title: "End", accent: kind.color, value: beacons.end,
                    range: min(frameCount, beacons.startOffset.wrappedValue + 1)...frameCount, onCommit: beacons.changedEnd
                )
            case .loopStart:
                BeaconValuePopover(
                    title: "Loop Start", accent: kind.color, value: beacons.loopStart,
                    range: 0...max(0, beacons.loopEnd.wrappedValue - 1), onCommit: beacons.changedLoop
                )
            case .loopEnd:
                BeaconValuePopover(
                    title: "Loop End", accent: kind.color, value: beacons.loopEnd,
                    range: min(frameCount, beacons.loopStart.wrappedValue + 1)...frameCount, onCommit: beacons.changedLoop
                )
        }
    }
}

/// Right-click value editor for a single waveform beacon: type or step an exact
/// frame index. Commits through the same callback the drag uses.
private struct BeaconValuePopover: View {
    let title: String
    let accent: Color
    var value: Binding<Int>
    let range: ClosedRange<Int>
    var onCommit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text(title)
                .font(Design.Typography.sectionTitle)
                .foregroundStyle(accent)

            HStack(spacing: Design.Spacing.sm) {
                TextField("0", value: bound, format: .number)
                    .font(Design.Typography.value)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 96)
                    .focused($focused)
                    .onSubmit { dismiss() }
                Stepper("", value: bound, in: range)
                    .labelsHidden()
                Text("frames")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Design.Spacing.md)
        .onAppear { focused = true }
    }

    private var bound: Binding<Int> {
        Binding(
            get: { min(range.upperBound, max(range.lowerBound, value.wrappedValue)) },
            set: {
                value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0))
                onCommit()
            }
        )
    }
}

enum WaveformHandleKind: Equatable {
    case startOffset
    case end
    case loopStart
    case loopEnd

    var isLoop: Bool {
        switch self {
            case .loopStart, .loopEnd:
                true
            case .startOffset, .end:
                false
        }
    }

    var color: Color {
        switch self {
            case .startOffset, .end:
                Design.Accent.startOffset
            case .loopStart, .loopEnd:
                Design.Accent.loop
        }
    }

    var width: CGFloat {
        switch self {
            case .loopStart, .loopEnd:
                2
            case .startOffset, .end:
                3
        }
    }

    var systemImage: String {
        switch self {
            case .startOffset:
                "play.fill"
            case .end:
                "stop.fill"
            case .loopStart:
                "repeat"
            case .loopEnd:
                "repeat"
        }
    }
}
