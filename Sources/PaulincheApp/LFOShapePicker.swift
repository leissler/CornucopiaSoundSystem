import PaulincheCore
import SwiftUI

/// Segmented LFO-shape selector drawing one waveform cycle per segment —
/// glyphs read faster than the words they replace.
struct LFOShapePicker: View {
    @Binding var selection: WavetableLFOShape

    var body: some View {
        HStack(spacing: 2) {
            ForEach(WavetableLFOShape.allCases, id: \.self) { shape in
                Button {
                    selection = shape
                } label: {
                    LFOShapeGlyph(shape: shape)
                        .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(selection == shape ? Color.accentColor : Color.secondary)
                        .frame(width: 24, height: 11)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 5)
                        .background(
                            RoundedRectangle(cornerRadius: Design.Radius.tile)
                                .fill(selection == shape ? Color.accentColor.opacity(0.16) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(shape.displayName)
                .accessibilityLabel(shape.displayName)
                .accessibilityAddTraits(selection == shape ? .isSelected : [])
            }

            Spacer(minLength: 0)
        }
    }
}

private struct LFOShapeGlyph: Shape {
    let shape: WavetableLFOShape

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        switch shape {
            case .sine:
                let steps = 24
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                for step in 1...steps {
                    let t = Double(step) / Double(steps)
                    path.addLine(to: CGPoint(
                        x: rect.minX + t * w,
                        y: rect.midY - sin(t * 2 * .pi) * h / 2
                    ))
                }
            case .triangle:
                path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            case .saw:
                path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            case .square:
                path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return path
    }
}

private extension WavetableLFOShape {
    var displayName: String {
        switch self {
            case .sine:
                "Sine"
            case .triangle:
                "Triangle"
            case .saw:
                "Saw"
            case .square:
                "Square"
        }
    }
}
