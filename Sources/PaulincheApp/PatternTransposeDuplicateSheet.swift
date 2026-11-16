import SwiftUI
import PaulincheCore

/// Musical duplicate: copies the pattern at `orderIndex` and offsets each channel
/// by its own semitone amount, so a riff can be moved up a fifth on one voice
/// while the bass stays put. Confirming inserts the transposed copy directly
/// behind the source order.
struct PatternTransposeDuplicateSheet: View {
    @Bindable var model: PaulincheAppModel
    let orderIndex: Int
    @Environment(\.dismiss) private var dismiss
    @State private var semitones: [Int]

    private let range = -48...48

    init(model: PaulincheAppModel, orderIndex: Int) {
        self.model = model
        self.orderIndex = orderIndex
        _semitones = State(initialValue: Array(repeating: 0, count: max(1, model.song.channelCount)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.lg) {
            VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                Text("Duplicate with Transposition")
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: Design.Spacing.xs) {
                ForEach(semitones.indices, id: \.self) { channel in
                    Stepper(value: $semitones[channel], in: range) {
                        HStack(spacing: Design.Spacing.sm) {
                            Text("Channel \(channel + 1)")
                            Spacer()
                            Text(signedLabel(semitones[channel]))
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 34, alignment: .trailing)
                            Text(intervalName(semitones[channel]))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 90, alignment: .leading)
                        }
                    }
                }
            }

            HStack {
                Button("Reset") {
                    semitones = Array(repeating: 0, count: semitones.count)
                }
                .disabled(semitones.allSatisfy { $0 == 0 })

                Spacer()

                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Duplicate") { confirm() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(Design.Spacing.xl)
        .frame(width: 380)
    }

    private var subtitle: String {
        guard let patternID = model.patternID(forOrder: orderIndex) else {
            return "Copies the pattern and shifts each channel by the given semitones."
        }
        return "Copies pattern \(patternID) and shifts each channel by the given semitones."
    }

    private func confirm() {
        model.duplicatePattern(atOrder: orderIndex, transposing: semitones)
        dismiss()
    }

    private func signedLabel(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    /// A short musical name for a semitone offset (interval within the octave,
    /// plus a count of whole octaves) so the amounts read musically, not just
    /// numerically.
    private func intervalName(_ value: Int) -> String {
        guard value != 0 else { return "unison" }
        let magnitude = abs(value)
        let octaves = magnitude / 12
        let step = magnitude % 12
        let names = ["", "min 2nd", "maj 2nd", "min 3rd", "maj 3rd", "4th",
                     "tritone", "5th", "min 6th", "maj 6th", "min 7th", "maj 7th"]
        var parts: [String] = []
        if octaves > 0 { parts.append(octaves == 1 ? "octave" : "\(octaves) oct") }
        if step > 0 { parts.append(names[step]) }
        return (value < 0 ? "down " : "up ") + parts.joined(separator: " + ")
    }
}
