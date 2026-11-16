import CoreGraphics
import Foundation
import ImageIO

enum OCSShowcaseArtwork {
    static let width = 320
    static let height = 256
    static let bytesPerRow = width / 8
    static let planeByteCount = bytesPerRow * height

    enum ArtworkError: Error {
        case missingResource
        case invalidResource
        case drawingFailed
    }

    private struct RGB {
        var red: UInt8
        var green: UInt8
        var blue: UInt8
    }

    // Index order is part of the generated 3-bitplane display contract.
    private static let palette: [RGB] = [
        RGB(red: 0x02, green: 0x03, blue: 0x0a),
        RGB(red: 0x07, green: 0x14, blue: 0x2c),
        RGB(red: 0x07, green: 0x37, blue: 0x6b),
        RGB(red: 0x0e, green: 0xa5, blue: 0xff),
        RGB(red: 0xd7, green: 0x86, blue: 0x15),
        RGB(red: 0xff, green: 0xcf, blue: 0x61),
        RGB(red: 0xc5, green: 0x1f, blue: 0x2e),
        RGB(red: 0xf3, green: 0xdf, blue: 0xb3),
    ]

    static func planarData(songTitle: String) throws -> Data {
        var pixels = try loadPaletteIndices()

        fill(
            pixels: &pixels,
            x: 0,
            y: 166,
            width: width,
            height: height - 166,
            color: 1
        )
        drawText(
            "PAULINCHE // OCS SHOWCASE",
            x: 8,
            y: 170,
            color: 5,
            pixels: &pixels
        )
        drawText(
            displayTitle(songTitle),
            x: 8,
            y: 180,
            color: 7,
            pixels: &pixels
        )

        drawText("CH1", x: 8, y: 194, color: 4, pixels: &pixels)
        drawText("CH2", x: 168, y: 194, color: 4, pixels: &pixels)
        drawText("CH3", x: 8, y: 205, color: 4, pixels: &pixels)
        drawText("CH4", x: 168, y: 205, color: 4, pixels: &pixels)
        drawText("ORD", x: 8, y: 218, color: 4, pixels: &pixels)
        drawText("PAT", x: 56, y: 218, color: 4, pixels: &pixels)
        drawText("ROW", x: 104, y: 218, color: 4, pixels: &pixels)
        drawText("TICK", x: 168, y: 218, color: 4, pixels: &pixels)
        drawText("CPU", x: 232, y: 218, color: 4, pixels: &pixels)
        drawText("SONG", x: 8, y: 232, color: 4, pixels: &pixels)
        drawText(
            "CORNUCOPIA // EXACT PLAYER // PAL 50 HZ",
            x: 38,
            y: 246,
            color: 2,
            pixels: &pixels
        )

        return planarize(pixels)
    }

    private static func loadPaletteIndices() throws -> [UInt8] {
        guard let url = Bundle.module.url(
            forResource: "ocs-showcase-hero",
            withExtension: "png"
        ),
        let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
        image.width == width,
        image.height == height
        else {
            throw ArtworkError.missingResource
        }

        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
            | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw ArtworkError.drawingFailed
        }

        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        return stride(from: 0, to: rgba.count, by: 4).map { offset in
            nearestPaletteIndex(
                red: rgba[offset],
                green: rgba[offset + 1],
                blue: rgba[offset + 2]
            )
        }
    }

    private static func nearestPaletteIndex(
        red: UInt8,
        green: UInt8,
        blue: UInt8
    ) -> UInt8 {
        var bestIndex = 0
        var bestDistance = Int.max
        for (index, candidate) in palette.enumerated() {
            let redDelta = Int(red) - Int(candidate.red)
            let greenDelta = Int(green) - Int(candidate.green)
            let blueDelta = Int(blue) - Int(candidate.blue)
            let distance = redDelta * redDelta
                + greenDelta * greenDelta
                + blueDelta * blueDelta
            if distance < bestDistance {
                bestIndex = index
                bestDistance = distance
            }
        }
        return UInt8(bestIndex)
    }

    private static func planarize(_ pixels: [UInt8]) -> Data {
        var planes = [UInt8](repeating: 0, count: planeByteCount * 3)
        for y in 0..<height {
            for byteX in 0..<bytesPerRow {
                for bit in 0..<8 {
                    let pixel = pixels[y * width + byteX * 8 + bit]
                    let mask = UInt8(1 << (7 - bit))
                    for plane in 0..<3 where pixel & UInt8(1 << plane) != 0 {
                        planes[plane * planeByteCount + y * bytesPerRow + byteX] |= mask
                    }
                }
            }
        }
        return Data(planes)
    }

    private static func displayTitle(_ title: String) -> String {
        let normalized = title
            .uppercased()
            .map { glyphs[$0] == nil ? " " : String($0) }
            .joined()
        return String(normalized.prefix(50))
    }

    private static func fill(
        pixels: inout [UInt8],
        x: Int,
        y: Int,
        width: Int,
        height: Int,
        color: UInt8
    ) {
        for row in max(0, y)..<min(Self.height, y + height) {
            for column in max(0, x)..<min(Self.width, x + width) {
                pixels[row * Self.width + column] = color
            }
        }
    }

    private static func drawText(
        _ text: String,
        x: Int,
        y: Int,
        color: UInt8,
        pixels: inout [UInt8]
    ) {
        var cursor = x
        for character in text.uppercased() {
            guard let rows = glyphs[character] else {
                cursor += 6
                continue
            }
            for (row, bits) in rows.enumerated() {
                for column in 0..<5 where bits & UInt8(1 << (4 - column)) != 0 {
                    let pixelX = cursor + column
                    let pixelY = y + row
                    guard pixelX >= 0, pixelX < width, pixelY >= 0, pixelY < height else {
                        continue
                    }
                    pixels[pixelY * width + pixelX] = color
                }
            }
            cursor += 6
        }
    }

    static func glyphRows(for character: Character) -> [UInt8]? {
        glyphs[character]
    }

    private static let glyphs: [Character: [UInt8]] = [
        " ": [0, 0, 0, 0, 0, 0, 0],
        "%": [0b11001, 0b11010, 0b00100, 0b01000, 0b10110, 0b00110, 0],
        "-": [0, 0, 0, 0b11111, 0, 0, 0],
        ".": [0, 0, 0, 0, 0, 0b01100, 0b01100],
        "/": [0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0, 0],
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00010, 0b00100, 0b01000, 0b11111],
        "3": [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b10000, 0b11110, 0b00001, 0b00001, 0b11110],
        "6": [0b01110, 0b10000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00001, 0b01110],
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01111, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b01111],
        "D": [0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01111, 0b10000, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111],
        "H": [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "I": [0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "J": [0b00111, 0b00010, 0b00010, 0b00010, 0b10010, 0b10010, 0b01100],
        "K": [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b11001, 0b10101, 0b10011, 0b10011, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "Q": [0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        "X": [0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001],
        "Y": [0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100],
        "Z": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111],
    ]
}
