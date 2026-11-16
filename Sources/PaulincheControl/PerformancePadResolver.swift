import Foundation
import PaulincheCore

public struct PerformancePadTarget: Equatable, Sendable {
    public var note: Note
    public var instrumentIndex: Int

    public init(note: Note, instrumentIndex: Int) {
        self.note = note
        self.instrumentIndex = max(0, instrumentIndex)
    }
}

/// Resolves physical pad identity against product state. CompleteControl stays
/// song-agnostic; recording and auditioning consume the same target here.
public enum PerformancePadResolver {
    public static func target(
        forPad index: Int,
        mode: PerformancePadMode,
        state: PaulincheAppState,
        noteInputOctave: Int
    ) -> PerformancePadTarget? {
        guard (0..<16).contains(index) else { return nil }
        switch mode {
            case .drumKit:
                guard state.song.instruments.indices.contains(index) else { return nil }
                return PerformancePadTarget(
                    note: state.song.instruments[index].auditionRootNote,
                    instrumentIndex: index
                )

            case .chromaticMonophonic, .chromaticPolyphonic:
                let instrumentIndex = state.selectedInstrument ?? state.cell()?.instrument
                guard let instrumentIndex,
                      state.song.instruments.indices.contains(instrumentIndex)
                else { return nil }
                let root = Note(.c, octave: SurfaceUIState.clampedNoteInputOctave(noteInputOctave)).midiNote
                guard let note = Note(midiNote: root + index) else { return nil }
                return PerformancePadTarget(note: note, instrumentIndex: instrumentIndex)
        }
    }
}
