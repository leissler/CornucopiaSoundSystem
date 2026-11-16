import PaulincheCore
import SwiftUI

struct SampleWaveformView: View {
    fileprivate static let waveformColor = Design.Waveform.trace
    fileprivate static let waveformBackgroundColor = Color(nsColor: .textBackgroundColor).opacity(0.82)
    fileprivate static let loopRegionColor = Design.Waveform.trace.opacity(0.12)
    fileprivate static let loopMarkerColor = Design.Waveform.loopMarker

    var summary: WaveformSummary
    var loop: SampleLoop?
    var playheadProgress: Double?
    var cornerRadius: CGFloat = 6
    var centerLineOpacity: Double = 0.35

    init(
        summary: WaveformSummary,
        loop: SampleLoop? = nil,
        playheadProgress: Double? = nil,
        cornerRadius: CGFloat = 6,
        centerLineOpacity: Double = 0.35
    ) {
        self.summary = summary
        self.loop = loop
        self.playheadProgress = playheadProgress
        self.cornerRadius = cornerRadius
        self.centerLineOpacity = centerLineOpacity
    }

    /// Convenience for callers that hold raw frames without a precomputed
    /// summary (wavetable frame strips, import candidates). Builds the summary
    /// once per view value — prefer the `summary:` initializer on hot paths.
    init(
        frames: [Float],
        loop: SampleLoop? = nil,
        playheadProgress: Double? = nil,
        cornerRadius: CGFloat = 6,
        centerLineOpacity: Double = 0.35
    ) {
        self.init(
            summary: WaveformSummary(frames: frames),
            loop: loop,
            playheadProgress: playheadProgress,
            cornerRadius: cornerRadius,
            centerLineOpacity: centerLineOpacity
        )
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(Self.waveformBackgroundColor)

            if let loop, summary.frameCount > 1 {
                WaveformLoopRegionOverlay(loop: loop, frameCount: summary.frameCount)
                    .equatable()
            }

            // .equatable() keeps the (expensive) trace stable across playhead
            // ticks, selection changes, and loop-marker edits — it only repaints
            // when the sampled waveform or center-line actually changes.
            WaveformTraceCanvas(
                summary: summary,
                centerLineOpacity: centerLineOpacity
            )
            .equatable()
        }
        // The playhead is decoration, not a layout peer. Keeping its GeometryReader
        // in an overlay prevents preview start/stop from changing the waveform's ideal
        // size while a surrounding ScrollView is negotiating its content height.
        .overlay {
            if let playheadProgress {
                WaveformPlayheadOverlay(progress: playheadProgress)
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        }
    }

    fileprivate static func displaySample(_ sample: CGFloat, gain: CGFloat) -> CGFloat {
        min(1, max(-1, sample * gain))
    }
}

private struct WaveformTraceCanvas: View, Equatable {
    var summary: WaveformSummary
    var centerLineOpacity: Double

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            guard !summary.isEmpty, size.width > 1, size.height > 1 else { return }

            let midY = size.height * 0.5
            let gain = CGFloat(summary.displayGain)

            var centerLine = Path()
            centerLine.move(to: CGPoint(x: 0, y: midY))
            centerLine.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(centerLine, with: .color(.secondary.opacity(centerLineOpacity)), lineWidth: 1)

            let buckets = summary.maxima.count
            let columns = max(2, Int(size.width.rounded(.down)))
            var envelope = Path()

            for column in 0..<columns {
                let start = column * buckets / columns
                let end = max(start + 1, (column + 1) * buckets / columns)
                var low = summary.minima[start]
                var high = summary.maxima[start]
                var index = start + 1
                while index < end {
                    low = min(low, summary.minima[index])
                    high = max(high, summary.maxima[index])
                    index += 1
                }

                let minimum = SampleWaveformView.displaySample(CGFloat(low), gain: gain)
                let maximum = SampleWaveformView.displaySample(CGFloat(high), gain: gain)
                let x = CGFloat(column) + 0.5
                var topY = midY - maximum * midY
                var bottomY = midY - minimum * midY
                if abs(bottomY - topY) < 1, maximum != 0 || minimum != 0 {
                    let y = (topY + bottomY) * 0.5
                    topY = max(0, y - 0.5)
                    bottomY = min(size.height, y + 0.5)
                }

                envelope.move(to: CGPoint(x: x, y: topY))
                envelope.addLine(to: CGPoint(x: x, y: bottomY))
            }

            context.stroke(envelope, with: .color(SampleWaveformView.waveformColor), lineWidth: 1)
        }
    }
}

private struct WaveformLoopRegionOverlay: View, Equatable {
    var loop: SampleLoop
    var frameCount: Int

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let height = max(1, proxy.size.height)
            let denominator = CGFloat(max(1, frameCount))
            let startX = CGFloat(min(max(0, loop.startFrame), frameCount)) / denominator * width
            let endX = CGFloat(min(max(0, loop.endFrame), frameCount)) / denominator * width
            let loopRect = CGRect(x: startX, y: 0, width: max(1, endX - startX), height: height)

            Path(loopRect)
                .fill(SampleWaveformView.loopRegionColor)

            Path { path in
                path.move(to: CGPoint(x: startX, y: 0))
                path.addLine(to: CGPoint(x: startX, y: height))
                path.move(to: CGPoint(x: endX, y: 0))
                path.addLine(to: CGPoint(x: endX, y: height))
            }
            .stroke(
                SampleWaveformView.loopMarkerColor.opacity(0.42),
                style: StrokeStyle(lineWidth: 1, dash: [3, 3])
            )
        }
        .allowsHitTesting(false)
    }
}

struct WaveformPlayheadOverlay: View {
    var progress: Double

    var body: some View {
        GeometryReader { proxy in
            let clampedProgress = min(1, max(0, progress))
            let x = clampedProgress * max(1, proxy.size.width)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.white.opacity(0.86))
                    .frame(width: 2)
                    .offset(x: x.rounded(.down))
                Rectangle()
                    .fill(SampleWaveformView.waveformColor)
                    .frame(width: 1)
                    .offset(x: x)
            }
        }
        .allowsHitTesting(false)
    }
}
