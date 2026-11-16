import PaulincheCore

struct SamplePhaseIncrementCacheKey: Equatable {
    var sourceKind: Int
    var sourceSampleRate: Double
    var rootMIDINote: Int
    var finetune: Int
    var fineTuneCents: Int
    var noteMIDINote: Int
    var outputSampleRate: Double
    var amigaPeriod: Double?
    var arpeggioSemitoneOffset: Int
    var vibratoPeriodOffset: Double
    var pitchVarianceCents: Double

    static func sourceKindValue(_ source: SampleSource?) -> Int {
        switch source?.kind {
            case .created:
                0
            case .importedMOD:
                1
            case .importedXM:
                2
            case .importedModule:
                3
            case .library:
                4
            case .file:
                5
            case nil:
                -1
        }
    }
}
