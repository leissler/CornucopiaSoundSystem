import Foundation

enum PatternWaveformLaneDisplayMode: String, CaseIterable, Identifiable {
    case energy
    case waveform

    var id: String { rawValue }

    var title: String {
        switch self {
            case .energy: "Energy"
            case .waveform: "Waveform"
        }
    }
}
