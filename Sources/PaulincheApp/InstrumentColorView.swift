import PaulincheCore
import SwiftUI

extension InstrumentColor {
    var swiftUIColor: Color {
        Color(verticalGradientRGB.center)
    }

    var swiftUIVerticalGradient: LinearGradient {
        let colors = verticalGradientRGB
        return LinearGradient(
            stops: [
                .init(color: Color(colors.top), location: 0),
                .init(color: Color(colors.center), location: 0.48),
                .init(color: Color(colors.bottom), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private extension Color {
    init(_ color: InstrumentColorRGB) {
        self.init(
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
        )
    }
}

struct InstrumentColorPickerButton: View {
    var resolvedColor: InstrumentColor
    var usesAutomaticColor: Bool
    var setColor: (InstrumentColor?) -> Void

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            RoundedRectangle(cornerRadius: Design.Radius.tile)
                .fill(resolvedColor.swiftUIVerticalGradient)
                .overlay {
                    RoundedRectangle(cornerRadius: Design.Radius.tile)
                        .stroke(.white.opacity(0.28), lineWidth: 1)
                }
                .frame(width: 42, height: 24)
        }
        .buttonStyle(.plain)
        .help("Change instrument color")
        .accessibilityLabel("Instrument color")
        .accessibilityValue(usesAutomaticColor ? "Automatic, \(resolvedColor.title)" : resolvedColor.title)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: Design.Spacing.md) {
                Text("Instrument Color")
                    .font(.headline)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(34), spacing: Design.Spacing.sm), count: 4),
                    spacing: Design.Spacing.sm
                ) {
                    ForEach(InstrumentColor.allCases) { color in
                        let isSelected = !usesAutomaticColor && color == resolvedColor
                        Button {
                            setColor(color)
                            isPresented = false
                        } label: {
                            InstrumentColorChoice(color: color, isSelected: isSelected)
                        }
                        .buttonStyle(.plain)
                        .help(color.title)
                        .accessibilityLabel(color.title)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }

                Divider()

                Button("Automatic (Instrument Number)") {
                    setColor(nil)
                    isPresented = false
                }
                .disabled(usesAutomaticColor)
            }
            .padding(Design.Spacing.lg)
        }
    }
}

private struct InstrumentColorChoice: View {
    var color: InstrumentColor
    var isSelected: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: Design.Radius.tile)
            .fill(color.swiftUIColor)
            .overlay {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .shadow(radius: 1)
                }
            }
            .frame(width: 34, height: 28)
    }
}
