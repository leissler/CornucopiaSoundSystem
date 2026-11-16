import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
            case .system:
                "Follow System"
            case .light:
                "Light"
            case .dark:
                "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
            case .system:
                nil
            case .light:
                .light
            case .dark:
                .dark
        }
    }

    static func normalizedRawValue(_ rawValue: String) -> String {
        AppAppearance(rawValue: rawValue)?.rawValue ?? AppAppearance.system.rawValue
    }
}
