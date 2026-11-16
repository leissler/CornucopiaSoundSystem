import KompleteKontrol
import KontrolSurfaceKit2
import PaulincheControl

/// Pure policy for Paulinche's four-channel hardware meters. The adapter supplies
/// normalized telemetry and an optional touch position; this mapper owns only the
/// deterministic assignment of product-level meter state to MK2 lamps.
public enum CompleteControlChannelMeterMapper {
    private static let functionButtons: [KKMK2ButtonLED] = [
        .function1, .function2, .function3, .function4,
    ]

    private static let stripButtons: [KKMK2ButtonLED] =
        (KKMK2ButtonLED.strip1.rawValue...KKMK2ButtonLED.strip25.rawValue)
            .compactMap(KKMK2ButtonLED.init(rawValue:))

    /// Stable channel hue arcs. Position and dark separators carry channel
    /// identity first; color reinforces it and creates the continuous rainbow.
    private static let hueArcs: [(start: Double, end: Double)] = [
        (188, 232),  // aqua -> blue
        (252, 318),  // violet -> pink
        (348, 415),  // red -> gold (wraps through 360)
        (88, 176),   // lime -> turquoise
    ]

    public static func lamps(
        for frame: ControlSurfaceMeterFrame,
        stripTouchPosition: Double? = nil
    ) -> [KKMK2ButtonLED: MK2LampState2] {
        switch frame.style {
            case .off:
                [:]
            case .functionKeys:
                functionKeyLamps(for: frame.levels)
            case .auroraStrip:
                auroraStripLamps(for: frame, touchPosition: stripTouchPosition)
        }
    }

    public static func functionKeyLamps(for levels: [Double]) -> [KKMK2ButtonLED: MK2LampState2] {
        Dictionary(uniqueKeysWithValues: zip(functionButtons, levels.prefix(functionButtons.count)).map { button, rawLevel in
            (button, functionKeyLamp(for: min(1, max(0, rawLevel))))
        })
    }

    private static func auroraStripLamps(
        for frame: ControlSurfaceMeterFrame,
        touchPosition: Double?
    ) -> [KKMK2ButtonLED: MK2LampState2] {
        let layout = auroraLayout(segmentCount: stripButtons.count)
        var lamps = Dictionary(
            uniqueKeysWithValues: stripButtons.map { ($0, MK2LampState2.off) }
        )

        for (channel, indices) in layout.channelIndices.enumerated() {
            guard !indices.isEmpty else { continue }
            let level = normalizedValue(frame.levels, at: channel)
            let peak = normalizedValue(frame.peaks, at: channel)
            let scaledLevel = level * Double(indices.count)
            let fullSegmentCount = min(indices.count, Int(scaledLevel.rounded(.down)))
            let edgeFraction = scaledLevel - Double(fullSegmentCount)
            let peakOffset = peak > 0
                ? min(indices.count - 1, max(0, Int((peak * Double(indices.count)).rounded(.up)) - 1))
                : nil

            for (offset, stripIndex) in indices.enumerated() {
                let intensity: UInt8
                if offset < fullSegmentCount {
                    intensity = 0x03
                } else if offset == fullSegmentCount, edgeFraction > 0 {
                    intensity = edgeIntensity(for: edgeFraction)
                } else {
                    continue
                }
                let color = auroraColor(channel: channel, offset: offset, count: indices.count)
                lamps[stripButtons[stripIndex]] = .on(color, intensity: intensity)
            }

            if let peakOffset {
                lamps[stripButtons[indices[peakOffset]]] = .white
            }
        }

        if let touchPosition {
            let clamped = min(1, max(0, touchPosition))
            let index = Int((clamped * Double(max(0, stripButtons.count - 1))).rounded())
            if stripButtons.indices.contains(index) {
                lamps[stripButtons[index]] = .white
            }
        }

        return lamps
    }

    private static func edgeIntensity(for fraction: Double) -> UInt8 {
        switch fraction {
            case ..<(1.0 / 3.0): 0x01
            case ..<(2.0 / 3.0): 0x02
            default: 0x03
        }
    }

    /// Reserves one dark separator between channels and distributes all remaining
    /// segments symmetrically. The current 25-segment MK2 becomes 6|5|5|6; a
    /// 35-segment variant naturally becomes 8|8|8|8.
    private static func auroraLayout(segmentCount: Int) -> AuroraLayout {
        let channelCount = 4
        let separatorCount = min(channelCount - 1, max(0, segmentCount - channelCount))
        let available = max(0, segmentCount - separatorCount)
        let baseWidth = available / channelCount
        var widths = Array(repeating: baseWidth, count: channelCount)
        let remainder = available % channelCount
        let symmetricRemainderOrder = [0, 3, 1, 2]
        for channel in symmetricRemainderOrder.prefix(remainder) {
            widths[channel] += 1
        }

        var cursor = 0
        var channels: [[Int]] = []
        for channel in 0..<channelCount {
            let end = min(segmentCount, cursor + widths[channel])
            channels.append(Array(cursor..<end))
            cursor = end
            if channel < channelCount - 1, cursor < segmentCount {
                cursor += 1
            }
        }
        return AuroraLayout(channelIndices: channels)
    }

    private static func auroraColor(channel: Int, offset: Int, count: Int) -> KKRGB {
        let arc = hueArcs[min(max(0, channel), hueArcs.count - 1)]
        let progress = count > 1 ? Double(offset) / Double(count - 1) : 0.5
        let hue = normalizedHue(arc.start + (arc.end - arc.start) * progress)
        return .hsv(hue, 0.92, 1.0)
    }

    private static func normalizedHue(_ hue: Double) -> Double {
        let wrapped = hue.truncatingRemainder(dividingBy: 360)
        return wrapped >= 0 ? wrapped : wrapped + 360
    }

    private static func normalizedValue(_ values: [Double], at index: Int) -> Double {
        guard values.indices.contains(index) else { return 0 }
        let value = values[index]
        return min(1, max(0, value.isFinite ? value : 0))
    }

    private static func functionKeyLamp(for level: Double) -> MK2LampState2 {
        switch level {
            case ...0:
                .off
            case ..<0.25:
                .on(KKRGB(red: 0x00, green: 0xff, blue: 0x00), intensity: 0x01)
            case ..<0.50:
                .on(KKRGB(red: 0x00, green: 0xff, blue: 0x00), intensity: 0x02)
            case ..<0.75:
                .on(KKRGB(red: 0x00, green: 0xff, blue: 0x00), intensity: 0x03)
            case ..<0.92:
                .on(KKRGB(red: 0xff, green: 0xbf, blue: 0x00), intensity: 0x03)
            default:
                .on(KKRGB(red: 0xff, green: 0x00, blue: 0x00), intensity: 0x03)
        }
    }
}

private struct AuroraLayout {
    var channelIndices: [[Int]]
}
