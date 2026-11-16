import Foundation

/// Maps physical keyboard keys to note offsets for tracker-style note entry.
///
/// Keyed by macOS virtual key codes (physical positions), not characters, so the
/// classic two-manual piano layout lands under the same fingers on QWERTZ and
/// QWERTY alike. Each value is a semitone offset above the edit octave's C.
enum PatternNoteKeyMap {
    private static let semitoneOffsets: [UInt16: Int] = [
        // Lower manual — edit octave (Z S X D C V G B H N J M, then , L . ; /)
        6: 0, 1: 1, 7: 2, 2: 3, 8: 4, 9: 5, 5: 6, 11: 7, 4: 8, 45: 9, 38: 10, 46: 11,
        43: 12, 37: 13, 47: 14, 41: 15, 44: 16,
        // Upper manual — edit octave + 1 (Q 2 W 3 E R 5 T 6 Y 7 U, then I 9 O 0 P)
        12: 12, 19: 13, 13: 14, 20: 15, 14: 16, 15: 17, 23: 18, 17: 19, 22: 20, 16: 21, 26: 22, 32: 23,
        34: 24, 25: 25, 31: 26, 29: 27, 35: 28,
    ]

    /// `]` raises and `[` lowers the edit octave.
    static let octaveUpKeyCode: UInt16 = 30
    static let octaveDownKeyCode: UInt16 = 33

    static func semitoneOffset(forKeyCode keyCode: UInt16) -> Int? {
        semitoneOffsets[keyCode]
    }
}
