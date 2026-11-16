import Foundation

public struct InstrumentColorRGB: Equatable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct InstrumentColorVerticalGradient: Equatable, Sendable {
    public var top: InstrumentColorRGB
    public var center: InstrumentColorRGB
    public var bottom: InstrumentColorRGB

    public init(top: InstrumentColorRGB, center: InstrumentColorRGB, bottom: InstrumentColorRGB) {
        self.top = top
        self.center = center
        self.bottom = bottom
    }
}

/// The 16 hardware-realizable instrument hues shared by the app, light guide,
/// and illuminated controller buttons. Brightness is deliberately presentation
/// state; projects persist only the stable hue assignment.
public enum InstrumentColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case red
    case cyan
    case yellow
    case blue
    case green
    case magenta
    case orange
    case azure
    case lime
    case violet
    case amber
    case indigo
    case mint
    case pink
    case scarlet
    case rose

    public var id: String { rawValue }

    /// Stable priority order for automatic instrument colors. The first nine
    /// entries represent the chromatic families that remain usefully distinct
    /// on MASCHINE MK3; the seven close neighbouring hues are used only after
    /// every distinct family has been assigned once.
    public static let automaticAssignmentOrder: [InstrumentColor] = [
        .red, .cyan, .yellow, .blue, .green, .magenta, .orange, .lime, .violet,
        .azure, .amber, .indigo, .mint, .pink, .scarlet, .rose,
    ]

    public var title: String {
        switch self {
            case .red: "Red"
            case .cyan: "Cyan"
            case .yellow: "Yellow"
            case .blue: "Blue"
            case .green: "Green"
            case .magenta: "Magenta"
            case .orange: "Orange"
            case .azure: "Azure"
            case .lime: "Lime"
            case .violet: "Violet"
            case .amber: "Amber"
            case .indigo: "Indigo"
            case .mint: "Mint"
            case .pink: "Pink"
            case .scarlet: "Scarlet"
            case .rose: "Rose"
        }
    }

    public var rgb: (red: UInt8, green: UInt8, blue: UInt8) {
        switch self {
            case .red: (0xff, 0x00, 0x00)
            case .cyan: (0x00, 0xff, 0xff)
            case .yellow: (0xff, 0xff, 0x00)
            case .blue: (0x00, 0x00, 0xff)
            case .green: (0x00, 0xff, 0x00)
            case .magenta: (0xff, 0x00, 0xff)
            case .orange: (0xff, 0x7f, 0x00)
            case .azure: (0x00, 0x7f, 0xff)
            case .lime: (0x7f, 0xff, 0x00)
            case .violet: (0x7f, 0x00, 0xff)
            case .amber: (0xff, 0xcf, 0x00)
            case .indigo: (0x3f, 0x00, 0xff)
            case .mint: (0x00, 0xff, 0x7f)
            case .pink: (0xff, 0x00, 0x7f)
            case .scarlet: (0xff, 0x3f, 0x00)
            case .rose: (0xff, 0x00, 0x3f)
        }
    }

    public var verticalGradientRGB: InstrumentColorVerticalGradient {
        let rgb = rgb
        let center = InstrumentColorRGB(red: rgb.red, green: rgb.green, blue: rgb.blue)
        return InstrumentColorVerticalGradient(
            top: InstrumentColorRGB(
                red: Self.highlighted(center.red),
                green: Self.highlighted(center.green),
                blue: Self.highlighted(center.blue)
            ),
            center: center,
            bottom: InstrumentColorRGB(
                red: Self.shadowed(center.red),
                green: Self.shadowed(center.green),
                blue: Self.shadowed(center.blue)
            )
        )
    }

    public static func fallback(forInstrumentIndex index: Int) -> InstrumentColor {
        let normalized = max(0, index) % automaticAssignmentOrder.count
        return automaticAssignmentOrder[normalized]
    }

    private static func highlighted(_ component: UInt8) -> UInt8 {
        UInt8((Double(component) + (255 - Double(component)) * 0.32).rounded())
    }

    private static func shadowed(_ component: UInt8) -> UInt8 {
        UInt8((Double(component) * 0.72).rounded())
    }
}
