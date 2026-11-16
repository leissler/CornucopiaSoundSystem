import Foundation

enum OCSShowcaseSpriteFont {
    static let height = 15
    static let spriteCount = 8
    static let spriteWords = 2 + height * 2 + 2
    static let spriteBytes = spriteWords * 2

    private static let glyphOrder = Array(" ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/-.\u{0025}")
    private static let glyphIndices = Dictionary(
        uniqueKeysWithValues: glyphOrder.enumerated().map { ($0.element, $0.offset) }
    )

    static func messageAssembly(songTitle: String) -> String {
        let title = normalized(songTitle)
        let message = "NOW PLAYING // \(title) // PAULINCHE OCS // CORNUCOPIA SOUND SYSTEM // "
        var indices = message.map { glyphIndices[$0] ?? 0 }
        while !indices.count.isMultiple(of: spriteCount) {
            indices.append(0)
        }
        let rows = indices.chunked(into: 20).map { chunk in
            "        dc.b    " + chunk.map(String.init).joined(separator: ",")
        }
        return """
        OCS_SPRITE_MESSAGE_LENGTH equ \(indices.count)
        Paulinche_ShowcaseSpriteMessage:
        \(rows.joined(separator: "\n"))
                even
        """
    }

    static var fontAssembly: String {
        var lines = [
            "Paulinche_ShowcaseSpriteFont:",
            "        ; Cornucopia 13x15 display face for OCS hardware sprites.",
            "        ; Broad double stems and clipped corners echo the logo.",
        ]
        for character in glyphOrder {
            lines.append("        ; \(character == " " ? "SPACE" : String(character))")
            let words = expandedRows(for: character)
            lines.append(
                "        dc.w    "
                    + words.map { String(format: "$%04x", $0) }.joined(separator: ",")
            )
        }
        lines.append("        even")
        return lines.joined(separator: "\n")
    }

    static var sineAssembly: String {
        let values = (0..<256).map { phase -> Int in
            let angle = Double(phase) * 2.0 * Double.pi / 256.0
            return Int((32.0 + 30.0 * sin(angle)).rounded())
        }
        return values.chunked(into: 16).map { chunk in
            "        dc.b    " + chunk.map(String.init).joined(separator: ",")
        }.joined(separator: "\n")
    }

    private static func normalized(_ text: String) -> String {
        let mapped = text.uppercased()
            .map { glyphIndices[$0] == nil ? " " : String($0) }
            .joined()
        let collapsed = mapped
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return collapsed.isEmpty ? "UNTITLED" : String(collapsed.prefix(32))
    }

    private static func expandedRows(for character: Character) -> [UInt16] {
        guard let source = OCSShowcaseArtwork.glyphRows(for: character) else {
            return [UInt16](repeating: 0, count: height)
        }
        let sourceRows = [0, 0, 1, 1, 2, 2, 3, 3, 3, 4, 4, 5, 5, 6, 6]
        let columnStarts = [0, 3, 5, 8, 10]
        let columnWidths = [3, 2, 3, 2, 3]
        var result = sourceRows.map { sourceRow -> UInt16 in
            var expanded: UInt16 = 0
            for sourceColumn in 0..<5 {
                guard source[sourceRow] & UInt8(1 << (4 - sourceColumn)) != 0 else {
                    continue
                }
                let startColumn = columnStarts[sourceColumn]
                let endColumn = startColumn + columnWidths[sourceColumn]
                for column in startColumn..<endColumn {
                    expanded |= UInt16(1 << (15 - column))
                }
            }
            return expanded
        }
        let cornerMask = UInt16(0b01111111111110) << 2
        result[0] &= cornerMask
        result[height - 1] &= cornerMask
        return result
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
