import Foundation

/// Validates before file I/O and before converting seconds to a frame count.
func renderTimeOption(_ flag: String, in options: [String], defaultValue: Double) throws -> Double {
    guard let index = options.firstIndex(of: flag) else { return defaultValue }
    guard options.indices.contains(index + 1), let value = Double(options[index + 1]),
          value.isFinite, flag == "--trim" ? value >= 0 : value > 0,
          value * 44_100 < Double(Int.max) else { throw CLIError.invalidTimeOption(flag) }
    return value
}
