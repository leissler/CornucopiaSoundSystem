import PaulincheCore
import SwiftUI

/// The song owns this timeline; instrument edits and all input routes use the
/// same undoable command. Tick zero is the start of the arrangement.
struct SongBankModulationCard: View {
    @Bindable var model: PaulincheAppModel
    let wavetable: WavetableInstrument

    private func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "Synthesis", bundle: .module, comment: "")
    }

    private var track: SongBankModulation {
        model.state.song.bankModulations.first { $0.instrumentID == wavetable.id }
            ?? SongBankModulation(instrumentID: wavetable.id, isEnabled: false,
                                  points: [.init(tick: 0, position: 0), .init(tick: 640, position: 1)])
    }

    private func change(_ edit: (inout SongBankModulation) -> Void) {
        var value = track
        edit(&value)
        model.updateSongBankModulation(value.normalized())
    }

    private func editPoint(_ id: UUID, _ edit: (inout SongBankModulation.Point) -> Void) {
        change { value in
            guard let index = value.points.firstIndex(where: { $0.id == id }) else { return }
            edit(&value.points[index])
        }
    }

    private var sketchPoints: [CGPoint] {
        let end = Double(max(1, track.points.last?.tick ?? 1))
        var result: [CGPoint] = []
        for (index, point) in track.points.enumerated() {
            if index > 0, track.points[index - 1].hold {
                result.append(CGPoint(x: Double(point.tick) / end, y: track.points[index - 1].position))
            }
            result.append(CGPoint(x: Double(point.tick) / end, y: point.position))
        }
        return result
    }

    var body: some View {
        EditorCard(title: text("Song Bank Motion"), isOn: Binding(
            get: { track.isEnabled }, set: { enabled in change { $0.isEnabled = enabled } }
        ), unavailableReason: wavetable.frameCount < 2 || wavetable.attack != nil
            ? text("Requires a multiframe bank without a PCM attack.") : nil) {
            Text(text("Song ticks select the bank position across notes and patterns. Overrides the instrument bank clock; pitch and volume envelopes stay independent."))
                .font(.caption2)
                .foregroundStyle(.secondary)
            EnvelopeSketchView(points: sketchPoints)
            ForEach(track.points) { point in
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    HStack {
                        IntegerParameterRow(title: text("Song Tick"), value: point.tick,
                            range: 0...65535, unit: "ticks", onChange: { tick in
                                editPoint(point.id) { $0.tick = tick }
                            })
                        Toggle(text("Hold"), isOn: Binding(get: { point.hold }, set: { hold in
                            editPoint(point.id) { $0.hold = hold }
                        })).toggleStyle(.checkbox).controlSize(.small)
                        Button(role: .destructive) { change { $0.points.removeAll { $0.id == point.id } } } label: {
                            Image(systemName: "minus.circle")
                        }.buttonStyle(.borderless).help(text("Remove Point"))
                            .accessibilityLabel(text("Remove Point"))
                            .disabled(track.points.count <= 1)
                    }
                    ParameterRow.percent(title: text("Bank Position"), value: point.position,
                        defaultValue: 0, setValue: { position in editPoint(point.id) { $0.position = position } })
                }
            }
            HStack {
                Button(text("Add Point")) {
                    change { value in
                        value.points.append(.init(tick: min(65535, (value.points.last?.tick ?? 0) + 80),
                                                  position: value.points.last?.position ?? 0))
                    }
                }.disabled((track.points.last?.tick ?? 0) >= 65535)
                Toggle(text("Loop Motion"), isOn: Binding(get: { track.loopStartTick != nil }, set: { enabled in
                    change { $0.loopStartTick = enabled ? 0 : nil }
                })).toggleStyle(.checkbox).disabled((track.points.last?.tick ?? 0) == 0)
            }.controlSize(.small)
            if let start = track.loopStartTick {
                IntegerParameterRow(title: text("Loop Start"), value: start,
                    range: 0...max(0, (track.points.last?.tick ?? 1) - 1), unit: "ticks",
                    onChange: { tick in change { $0.loopStartTick = tick } })
            }
        }
    }
}
