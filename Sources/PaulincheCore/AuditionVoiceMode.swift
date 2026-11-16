import Foundation

public enum AuditionVoiceMode: String, Codable, CaseIterable, Hashable, Sendable {
    case polyphonic
    case monophonic
    case arpeggio

    public var next: Self {
        switch self {
            case .polyphonic: .monophonic
            case .monophonic: .arpeggio
            case .arpeggio: .polyphonic
        }
    }

    public var recordsChordsAsArpeggios: Bool {
        self == .arpeggio
    }

    public var title: String {
        switch self {
            case .polyphonic: "Polyphonic"
            case .monophonic: "Monophonic"
            case .arpeggio: "Arpeggio"
        }
    }
}
