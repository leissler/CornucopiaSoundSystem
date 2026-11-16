import Foundation

/// Formatting boundary for human-readable number/unit pairs in the macOS app.
/// Hardware projections intentionally keep their own fixed-layout formatting.
enum AppUnitFormatter {
    static let separator = "\u{202F}"

    static func measured(_ value: String, unit: String) -> String {
        guard !unit.isEmpty else { return value }
        return value + separator + unit
    }

    static func integer(_ value: Int, unit: String) -> String {
        measured(value.formatted(.number), unit: unit)
    }

    static func decimal(
        _ value: Double,
        fractionDigits: Int,
        unit: String,
        alwaysShowsSign: Bool = false
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.usesGroupingSeparator = false
        if alwaysShowsSign {
            formatter.positivePrefix = "+"
        }
        let number = formatter.string(from: NSNumber(value: value)) ?? String(value)
        return measured(number, unit: unit)
    }

    static func unitSuffix(_ unit: String) -> String {
        guard !unit.isEmpty else { return "" }
        return separator + unit
    }

    static func protectingFinalUnitSeparator(in value: String) -> String {
        guard let separatorIndex = value.lastIndex(of: " ") else { return value }
        return String(value[..<separatorIndex]) + separator + value[value.index(after: separatorIndex)...]
    }
}
