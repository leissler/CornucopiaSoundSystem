import Foundation

/// Picks the most meaningful song title for an imported module: the name stored
/// inside the module, the source file name when that is blank, and only a generic
/// placeholder when neither is available.
func resolvedTitle(embedded: String, fallback: String, generic: String) -> String {
    if !embedded.isEmpty { return embedded }
    let trimmedFallback = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmedFallback.isEmpty ? generic : trimmedFallback
}
