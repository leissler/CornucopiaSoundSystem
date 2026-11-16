import AppKit
import SwiftUI

/// Central design tokens for the Paulinche UI — the single source of truth that
/// `DESIGN.md` documents in prose. New UI should reach for these instead of
/// re-deriving spacing, radii, accents, or value typography inline.
enum Design {

    enum Oscilloscope {
        static let defaultPersistenceSeconds: Double = 0.15
    }

    /// 4-based spacing scale. Replaces the scattered 4/6/8/10/12/16/22 literals.
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24

        /// Gap between a focusable pane's content and its keyboard-focus ring,
        /// so the ring frames the content instead of hugging it.
        static let focusInset: CGFloat = 6
    }

    /// Corner-radius scale: tiles < sections < panels < sheets.
    enum Radius {
        static let tile: CGFloat = 4
        static let section: CGFloat = 6
        static let panel: CGFloat = 8
        static let sheet: CGFloat = 14
    }

    /// Semantic editor-beacon accents. A waveform handle and the control group
    /// that drives the same value share one colour, so hue carries meaning.
    enum Accent {
        static let warning = Color.orange
        static let trim = Color.orange
        static let startOffset = Color(red: 0.33, green: 0.85, blue: 0.42)
        static let loop = Waveform.trace
    }

    /// Waveform rendering colours. The loop accent intentionally equals `trace`
    /// so the loop region shades in the waveform's own hue.
    enum Waveform {
        static let trace = Color(red: 0.18, green: 0.68, blue: 1.0)
        static let loopMarker = Color(red: 0.72, green: 0.83, blue: 0.95)
    }

    /// Purpose-built palette for the editable single-cycle canvas. The darker
    /// field and brighter zero line make precise amplitude drawing readable in
    /// both appearances without turning the surrounding editor into a toy UI.
    enum WavetableCanvas {
        static func background(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.055, green: 0.065, blue: 0.085)
                : Color(red: 0.93, green: 0.95, blue: 0.97)
        }

        static func grid(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.10)
                : Color.black.opacity(0.10)
        }

        static func zeroLine(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.48, green: 0.76, blue: 1.0).opacity(0.52)
                : Color(red: 0.0, green: 0.32, blue: 0.72).opacity(0.48)
        }

        static func trace(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.24, green: 0.75, blue: 1.0)
                : Color(red: 0.0, green: 0.40, blue: 0.82)
        }

        static func fill(colorScheme: ColorScheme) -> Color {
            trace(colorScheme: colorScheme).opacity(colorScheme == .dark ? 0.15 : 0.11)
        }

        static func samplePoint(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? .white.opacity(0.88) : .white
        }
    }

    /// Slice-editor canvas colours. This is a separate domain palette because
    /// the slice view needs analysis-friendly waveform, transient, handle, and
    /// playhead contrast on both light and dark canvases.
    enum SliceCanvas {
        static func overviewBackground(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.15, green: 0.16, blue: 0.19)
                : Color(red: 0.82, green: 0.84, blue: 0.86)
        }

        static func overviewEnvelope(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.44, green: 0.70, blue: 0.94)
                : Color(red: 0.02, green: 0.24, blue: 0.58)
        }

        static func overviewVisibleFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.10)
                : Color.white.opacity(0.25)
        }

        static func overviewVisibleStroke(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.64, blue: 0.28)
                : Color(red: 0.95, green: 0.48, blue: 0.16)
        }

        static func overviewBorder(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.16)
                : Color.black.opacity(0.18)
        }

        static func canvasGradient(colorScheme: ColorScheme) -> [Color] {
            colorScheme == .dark
                ? [
                    Color(red: 0.09, green: 0.10, blue: 0.12),
                    Color(red: 0.17, green: 0.18, blue: 0.21)
                ]
                : [
                    Color(red: 0.97, green: 0.97, blue: 0.97),
                    Color(red: 0.78, green: 0.78, blue: 0.78)
                ]
        }

        static func centerLine(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.56, green: 0.74, blue: 1.0).opacity(0.42)
                : Color(red: 0.0, green: 0.22, blue: 0.85).opacity(0.65)
        }

        static func selectionFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.54, blue: 0.20).opacity(0.28)
                : Color(red: 1.0, green: 0.72, blue: 0.38).opacity(0.26)
        }

        static func selectionGradient(colorScheme: ColorScheme) -> [Color] {
            colorScheme == .dark
                ? [
                    Color(red: 1.0, green: 0.52, blue: 0.18).opacity(0.30),
                    Color(red: 1.0, green: 0.62, blue: 0.26).opacity(0.16),
                    Color(red: 1.0, green: 0.52, blue: 0.18).opacity(0.30)
                ]
                : [
                    Color(red: 1.0, green: 0.56, blue: 0.18).opacity(0.34),
                    Color(red: 1.0, green: 0.66, blue: 0.28).opacity(0.16),
                    Color(red: 1.0, green: 0.56, blue: 0.18).opacity(0.34)
                ]
        }

        static func waveform(colorScheme: ColorScheme, isSelected: Bool) -> Color {
            if colorScheme == .dark {
                return isSelected
                    ? Color(red: 0.44, green: 0.74, blue: 1.0)
                    : Color(red: 0.32, green: 0.56, blue: 0.76)
            }
            return isSelected
                ? Color(red: 0.0, green: 0.27, blue: 0.64)
                : Color(red: 0.12, green: 0.36, blue: 0.56)
        }

        static func transient(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.80, green: 0.91, blue: 1.0).opacity(0.46)
                : Color(red: 0.0, green: 0.13, blue: 0.36).opacity(0.34)
        }

        static func zeroCrossing(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.62, green: 0.78, blue: 1.0).opacity(0.38)
                : Color(red: 0.0, green: 0.20, blue: 0.64).opacity(0.30)
        }

        static func playheadFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.80, blue: 0.24).opacity(0.32)
                : Color(red: 1.0, green: 0.98, blue: 0.28).opacity(0.50)
        }

        static func playheadStroke(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.86, blue: 0.34)
                : Color(red: 1.0, green: 0.99, blue: 0.36)
        }

        static func handleShadow(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.black.opacity(0.34)
                : Color.black.opacity(0.24)
        }

        static func handleFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.54, blue: 0.18).opacity(0.40)
                : Color(red: 1.0, green: 0.47, blue: 0.10).opacity(0.34)
        }

        static func gripFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.64, blue: 0.26).opacity(0.84)
                : Color(red: 1.0, green: 0.55, blue: 0.16).opacity(0.72)
        }

        static func gripStroke(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.78, blue: 0.48).opacity(0.60)
                : Color(red: 0.38, green: 0.16, blue: 0.04).opacity(0.72)
        }

        static func capFill(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.68, blue: 0.30).opacity(0.95)
                : Color(red: 1.0, green: 0.62, blue: 0.20).opacity(0.92)
        }

        static func capStroke(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 1.0, green: 0.84, blue: 0.56).opacity(0.66)
                : Color(red: 0.32, green: 0.13, blue: 0.03).opacity(0.72)
        }

        static func border(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.14)
                : Color.black.opacity(0.12)
        }
    }

    /// Selection colours for tracker elements that stay visible when their pane
    /// is not the active first responder.
    enum Selection {
        static func elementBackground(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.accentColor.opacity(0.36)
                : Color(red: 0.70, green: 0.86, blue: 1.0)
        }

        static func elementBorder(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.accentColor.opacity(0.78)
                : Color(red: 0.20, green: 0.48, blue: 0.92).opacity(0.56)
        }

        static func primaryText(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? .white : .primary
        }

        static func secondaryText(colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? .white.opacity(0.72) : .secondary
        }

        static func nsElementBackground(isDark: Bool, alpha: CGFloat = 1) -> NSColor {
            let color = isDark
                ? NSColor.controlAccentColor
                : NSColor(calibratedRed: 0.70, green: 0.86, blue: 1.0, alpha: 1)
            return color.withAlphaComponent(alpha)
        }

        static func nsElementBorder(isDark: Bool, alpha: CGFloat = 1) -> NSColor {
            let color = isDark
                ? NSColor.controlAccentColor
                : NSColor(calibratedRed: 0.20, green: 0.48, blue: 0.92, alpha: 1)
            return color.withAlphaComponent(alpha)
        }

        static func nsPrimaryText(isDark: Bool) -> NSColor {
            isDark ? .white : .labelColor
        }
    }

    /// Pattern ghost flags show per-channel voice occupancy behind tracker text.
    enum PatternGhostFlag {
        static func body(isDark: Bool, looped: Bool) -> NSColor {
            let color = looped
                ? NSColor.systemBlue
                : NSColor.systemTeal
            return color.withAlphaComponent(isDark ? 0.22 : 0.16)
        }

        static func edge(isDark: Bool, looped: Bool) -> NSColor {
            let color = looped
                ? NSColor.systemBlue
                : NSColor.systemTeal
            return color.withAlphaComponent(isDark ? 0.52 : 0.42)
        }

        static func cut(isDark: Bool) -> NSColor {
            NSColor.systemOrange.withAlphaComponent(isDark ? 0.82 : 0.72)
        }
    }

    /// Pattern waveform lanes show per-row amplitude occupancy in the tracker grid.
    enum PatternWaveformLane {
        static func channel(isDark: Bool, level: Double) -> NSColor {
            let level = min(1, max(0, level))
            let alpha = (isDark ? 0.18 : 0.13) + (level * (isDark ? 0.58 : 0.50))
            return NSColor.systemPurple.withAlphaComponent(alpha)
        }

        static func mix(isDark: Bool, level: Double) -> NSColor {
            let level = min(1, max(0, level))
            let alpha = (isDark ? 0.20 : 0.15) + (level * (isDark ? 0.58 : 0.50))
            let base = NSColor.systemGreen.blended(
                withFraction: isDark ? 0.16 : 0.24,
                of: .black
            ) ?? NSColor.systemGreen
            return base.withAlphaComponent(alpha)
        }

        static func guide(isDark: Bool) -> NSColor {
            NSColor.separatorColor.withAlphaComponent(isDark ? 0.24 : 0.30)
        }
    }

    /// Value/label typography. Numeric values render monospaced for column
    /// alignment; section titles share one muted, semibold caption style.
    enum Typography {
        static let sectionTitle = Font.caption.weight(.semibold)
        static let value = Font.system(.body, design: .monospaced)
        static let valueCompact = Font.system(.caption, design: .monospaced)
    }
}
