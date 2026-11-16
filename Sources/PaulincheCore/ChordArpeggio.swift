import Foundation

/// Maps a set of simultaneously held notes onto the classic `0xy` arpeggio:
/// root = lowest pitch, `x`/`y` = semitone offsets of the next two chord
/// tones. Inversions normalize to root position — the only shape the effect
/// can express. Shared by the pattern recorder and the audition engine so
/// what you hear while holding a chord is exactly what gets written.
public enum ChordArpeggio {
    public struct Encoding: Equatable, Sendable {
        public let rootNote: Note
        /// High nibble `x`, low nibble `y`; a two-note chord encodes `x0`.
        public let effectArgument: UInt8

        public init(rootNote: Note, effectArgument: UInt8) {
            self.rootNote = rootNote
            self.effectArgument = effectArgument
        }
    }

    public enum Result: Equatable, Sendable {
        case single(Note)
        case arpeggio(Encoding)
        /// An interval exceeds the nibble range (15 semitones) — the chord
        /// cannot be expressed as `0xy`.
        case unencodable
    }

    /// Distinct pitches, ascending. More than three held notes use the lowest
    /// three — the effect has no room for a fourth voice.
    public static func encode(_ notes: [Note]) -> Result {
        let pitches = Set(notes.map(\.midiNote)).sorted()
        guard let rootMidi = pitches.first else { return .unencodable }
        guard let root = Note(midiNote: rootMidi) else { return .unencodable }
        guard pitches.count > 1 else { return .single(root) }

        let x = pitches[1] - rootMidi
        let y = pitches.count > 2 ? pitches[2] - rootMidi : 0
        guard x <= 0x0f, y <= 0x0f else { return .unencodable }
        return .arpeggio(Encoding(rootNote: root, effectArgument: UInt8((x << 4) | y)))
    }
}
