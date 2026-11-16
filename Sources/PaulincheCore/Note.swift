import Foundation

public enum PitchClass: Int, Codable, CaseIterable, Sendable {
    case c = 0
    case cSharp
    case d
    case dSharp
    case e
    case f
    case fSharp
    case g
    case gSharp
    case a
    case aSharp
    case b

    public var trackerName: String {
        switch self {
            case .c: "C-"
            case .cSharp: "C#"
            case .d: "D-"
            case .dSharp: "D#"
            case .e: "E-"
            case .f: "F-"
            case .fSharp: "F#"
            case .g: "G-"
            case .gSharp: "G#"
            case .a: "A-"
            case .aSharp: "A#"
            case .b: "B-"
        }
    }
}

public struct Note: Codable, Equatable, Hashable, Sendable {
    public var pitchClass: PitchClass
    public var octave: Int

    public init(_ pitchClass: PitchClass, octave: Int) {
        self.pitchClass = pitchClass
        self.octave = octave
    }

    public init?(midiNote: Int) {
        guard (0...127).contains(midiNote) else { return nil }
        guard let pitchClass = PitchClass(rawValue: midiNote % 12) else { return nil }
        self.pitchClass = pitchClass
        self.octave = (midiNote / 12) - 1
    }

    public var midiNote: Int {
        (octave + 1) * 12 + pitchClass.rawValue
    }

    public var trackerName: String {
        "\(pitchClass.trackerName)\(octave)"
    }

    /// The nearest integer Amiga period for this equal-tempered note, anchored
    /// at C-4 = 214. Imported modules can keep their exact source period on the
    /// pattern cell; native composition tools use this value for pitch effects.
    public var amigaPeriod: UInt16 {
        let period = 214.0 * pow(2.0, Double(Note(.c, octave: 4).midiNote - midiNote) / 12.0)
        return UInt16(min(65_535, max(1, Int(period.rounded()))))
    }
}
