import Foundation

enum PatternChannelSeparationStyle: String, CaseIterable, Identifiable {
    case verticalRules
    case alternatingBackgrounds

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
            case .verticalRules:
                "Rules"
            case .alternatingBackgrounds:
                "Odd/Even"
        }
    }
}
