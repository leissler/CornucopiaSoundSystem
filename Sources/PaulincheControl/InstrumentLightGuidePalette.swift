import Foundation
import PaulincheCore

/// A semantic light-guide color. The intensity is kept separate because the
/// S-Series MK2 hardware exposes four useful brightness levels per palette hue.
public struct ControlLightGuideColor: Codable, Equatable, Sendable {
    public var color: ControlRGB
    public var intensity: UInt8

    public init(color: ControlRGB, intensity: UInt8 = 3) {
        self.color = color
        self.intensity = min(3, intensity)
    }

    /// The RGB value the four-level hardware palette is expected to emit.
    public var displayedColor: ControlRGB {
        let scale = [0.25, 0.5, 0.75, 1.0][Int(intensity)]
        return ControlRGB(
            red: UInt8(Double(color.red) * scale),
            green: UInt8(Double(color.green) * scale),
            blue: UInt8(Double(color.blue) * scale)
        )
    }
}

public struct ControlSurfaceTone: Equatable, Hashable, Sendable {
    public var midiNote: Int
    public var instrumentIndex: Int

    public init(midiNote: Int, instrumentIndex: Int) {
        self.midiNote = midiNote
        self.instrumentIndex = max(0, instrumentIndex)
    }
}

/// Playback-owned note feedback. Keys stay MIDI-addressed; performance pads use
/// printed panel order (`0` is Pad 1); active instruments drive optional group
/// button feedback without exposing hardware button names to the app.
public struct ControlSurfaceLightGuideFrame: Equatable, Sendable {
    public var keyColors: [Int: ControlLightGuideColor]
    public var padColors: [Int: ControlLightGuideColor]
    public var activeInstrumentColors: [Int: ControlLightGuideColor]

    public init(
        keyColors: [Int: ControlLightGuideColor] = [:],
        padColors: [Int: ControlLightGuideColor] = [:],
        activeInstrumentColors: [Int: ControlLightGuideColor] = [:]
    ) {
        self.keyColors = keyColors
        self.padColors = padColors
        self.activeInstrumentColors = activeInstrumentColors
    }
}

/// Stable, hardware-realizable colors for as many as 64 instruments. The first
/// bank deliberately jumps around the hue wheel so adjacent instrument indices
/// remain easy to distinguish; later banks reuse those hues at lower intensity.
public enum InstrumentLightGuidePalette {
    public static let capacity = 64

    private static let bankIntensities: [UInt8] = [3, 2, 1, 0]

    public static func color(
        forInstrumentIndex instrumentIndex: Int,
        assignedColor: InstrumentColor? = nil
    ) -> ControlLightGuideColor {
        let normalizedIndex = max(0, instrumentIndex) % capacity
        let color = assignedColor ?? .fallback(forInstrumentIndex: normalizedIndex)
        let rgb = color.rgb
        return ControlLightGuideColor(
            color: ControlRGB(red: rgb.red, green: rgb.green, blue: rgb.blue),
            intensity: bankIntensities[normalizedIndex / InstrumentColor.allCases.count]
        )
    }
}

/// Collapses all currently audible voices onto the physical key positions. A
/// collision is mixed in linear sRGB, then quantized perceptually to the closest
/// color and intensity the MK2 light guide can actually display.
public enum ControlSurfaceLightGuideProjector {
    /// CompleteControl's factory chromatic pad map starts at General MIDI note 36.
    public static let defaultPadRootMIDINote = 36

    public static func frame(
        for tones: [ControlSurfaceTone],
        instrumentColors: [InstrumentColor?] = [],
        includeInstrumentButtonActivity: Bool = false,
        padRootMIDINote: Int = Self.defaultPadRootMIDINote
    ) -> ControlSurfaceLightGuideFrame {
        let grouped = Dictionary(grouping: tones, by: \.midiNote)
        var keyColors: [Int: ControlLightGuideColor] = [:]
        keyColors.reserveCapacity(grouped.count)
        for (midiNote, keyTones) in grouped {
            let instrumentIndices = Set(keyTones.map(\.instrumentIndex)).sorted()
            guard let first = instrumentIndices.first else { continue }
            if instrumentIndices.count == 1 {
                keyColors[midiNote] = color(forInstrumentIndex: first, instrumentColors: instrumentColors)
            } else {
                let colors = instrumentIndices.map {
                    color(forInstrumentIndex: $0, instrumentColors: instrumentColors)
                }
                keyColors[midiNote] = mixedHardwareColor(colors)
            }
        }
        let padColors: [Int: ControlLightGuideColor] = Dictionary(
            uniqueKeysWithValues: keyColors.compactMap { midiNote, color in
            guard (padRootMIDINote..<(padRootMIDINote + 16)).contains(midiNote) else { return nil }
            return (midiNote - padRootMIDINote, color)
        })
        let activeInstrumentColors: [Int: ControlLightGuideColor] = includeInstrumentButtonActivity
            ? Dictionary(uniqueKeysWithValues: Set(tones.map(\.instrumentIndex)).map { index in
                let light = color(forInstrumentIndex: index, instrumentColors: instrumentColors)
                return (index, ControlLightGuideColor(color: light.color, intensity: 3))
            })
            : [:]
        return ControlSurfaceLightGuideFrame(
            keyColors: keyColors,
            padColors: padColors,
            activeInstrumentColors: activeInstrumentColors
        )
    }

    private static func color(
        forInstrumentIndex index: Int,
        instrumentColors: [InstrumentColor?]
    ) -> ControlLightGuideColor {
        let assigned = instrumentColors.indices.contains(index) ? instrumentColors[index] : nil
        return InstrumentLightGuidePalette.color(forInstrumentIndex: index, assignedColor: assigned)
    }

    private static let hardwareBaseColors: [ControlRGB] = [
        ControlRGB(red: 0xff, green: 0x00, blue: 0x00),
        ControlRGB(red: 0xff, green: 0x3f, blue: 0x00),
        ControlRGB(red: 0xff, green: 0x7f, blue: 0x00),
        ControlRGB(red: 0xff, green: 0xcf, blue: 0x00),
        ControlRGB(red: 0xff, green: 0xff, blue: 0x00),
        ControlRGB(red: 0x7f, green: 0xff, blue: 0x00),
        ControlRGB(red: 0x00, green: 0xff, blue: 0x00),
        ControlRGB(red: 0x00, green: 0xff, blue: 0x7f),
        ControlRGB(red: 0x00, green: 0xff, blue: 0xff),
        ControlRGB(red: 0x00, green: 0x7f, blue: 0xff),
        ControlRGB(red: 0x00, green: 0x00, blue: 0xff),
        ControlRGB(red: 0x3f, green: 0x00, blue: 0xff),
        ControlRGB(red: 0x7f, green: 0x00, blue: 0xff),
        ControlRGB(red: 0xff, green: 0x00, blue: 0xff),
        ControlRGB(red: 0xff, green: 0x00, blue: 0x7f),
        ControlRGB(red: 0xff, green: 0x00, blue: 0x3f),
        ControlRGB(red: 0xff, green: 0xff, blue: 0xff),
    ]

    private static let hardwareCandidates: [ControlLightGuideColor] = {
        hardwareBaseColors.flatMap { base in
            (0...3).map { ControlLightGuideColor(color: base, intensity: UInt8($0)) }
        }
    }()

    private static func mixedHardwareColor(_ colors: [ControlLightGuideColor]) -> ControlLightGuideColor {
        let linearColors = colors.map { linearRGB($0.displayedColor) }
        let count = Double(linearColors.count)
        let target = LinearRGB(
            red: linearColors.reduce(0) { $0 + $1.red } / count,
            green: linearColors.reduce(0) { $0 + $1.green } / count,
            blue: linearColors.reduce(0) { $0 + $1.blue } / count
        )
        let targetLab = oklab(target)
        return hardwareCandidates.min { lhs, rhs in
            distanceSquared(oklab(linearRGB(lhs.displayedColor)), targetLab)
                < distanceSquared(oklab(linearRGB(rhs.displayedColor)), targetLab)
        } ?? colors[0]
    }

    private struct LinearRGB {
        var red: Double
        var green: Double
        var blue: Double
    }

    private struct OKLab {
        var lightness: Double
        var a: Double
        var b: Double
    }

    private static func linearRGB(_ color: ControlRGB) -> LinearRGB {
        func decode(_ component: UInt8) -> Double {
            let value = Double(component) / 255
            return value <= 0.04045
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        return LinearRGB(red: decode(color.red), green: decode(color.green), blue: decode(color.blue))
    }

    private static func oklab(_ color: LinearRGB) -> OKLab {
        let l = 0.4122214708 * color.red + 0.5363325363 * color.green + 0.0514459929 * color.blue
        let m = 0.2119034982 * color.red + 0.6806995451 * color.green + 0.1073969566 * color.blue
        let s = 0.0883024619 * color.red + 0.2817188376 * color.green + 0.6299787005 * color.blue
        let lRoot = cbrt(l)
        let mRoot = cbrt(m)
        let sRoot = cbrt(s)
        return OKLab(
            lightness: 0.2104542553 * lRoot + 0.7936177850 * mRoot - 0.0040720468 * sRoot,
            a: 1.9779984951 * lRoot - 2.4285922050 * mRoot + 0.4505937099 * sRoot,
            b: 0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.8086757660 * sRoot
        )
    }

    private static func distanceSquared(_ lhs: OKLab, _ rhs: OKLab) -> Double {
        let dl = lhs.lightness - rhs.lightness
        let da = lhs.a - rhs.a
        let db = lhs.b - rhs.b
        return dl * dl + da * da + db * db
    }
}
