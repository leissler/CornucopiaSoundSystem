import Foundation
import XCTest

final class AppTypographyTests: XCTestCase {
    func testAppNumberUnitPairsNeverUseBreakableSpaces() throws {
        let appSources = packageRoot.appendingPathComponent("Sources/PaulincheApp", isDirectory: true)
        let sourceURLs = try FileManager.default.contentsOfDirectory(
            at: appSources,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "swift" }

        let units = "dBFS|dB|Hz|kHz|ms|s|BPM|%|MB|KB|V|mm|ct|st|frames?|samples?|ticks?|steps?|rows?|ch"
        let patterns = [
            try NSRegularExpression(pattern: "[0-9](?:[.,][0-9]+)? (?:\(units))\\b"),
            try NSRegularExpression(pattern: "\\\\\\([^\\n]*\\) (?:\(units))\\b"),
            try NSRegularExpression(pattern: "\\\\\\([^\\n]*\\)%"),
        ]

        var violations: [String] = []
        for sourceURL in sourceURLs.sorted(by: { $0.path < $1.path }) {
            let source = try String(contentsOf: sourceURL, encoding: .utf8)
            let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
            for pattern in patterns {
                for match in pattern.matches(in: source, range: fullRange) {
                    guard let range = Range(match.range, in: source) else { continue }
                    let line = source[..<range.lowerBound].reduce(into: 1) { count, character in
                        if character == "\n" { count += 1 }
                    }
                    violations.append("\(sourceURL.lastPathComponent):\(line): \(source[range])")
                }
            }
        }

        XCTAssertTrue(
            violations.isEmpty,
            "Use U+202F or AppUnitFormatter between app values and units:\n\(violations.joined(separator: "\n"))"
        )
    }

    func testAppUnitFormatterDeclaresNarrowNoBreakSpace() throws {
        let formatterURL = packageRoot.appendingPathComponent("Sources/PaulincheApp/AppUnitFormatter.swift")
        let source = try String(contentsOf: formatterURL, encoding: .utf8)
        XCTAssertTrue(source.contains(#"static let separator = "\u{202F}""#))
    }

    private var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
