import Testing
import PaulincheCore
@testable import PaulincheControl

@Suite("Instrument light-guide palette")
struct InstrumentLightGuidePaletteTests {
    @Test("All 64 instrument slots have distinct hardware states")
    func paletteHas64DistinctStates() {
        let states = (0..<InstrumentLightGuidePalette.capacity).map {
            InstrumentLightGuidePalette.color(forInstrumentIndex: $0)
        }
        let signatures = Set(states.map {
            "\($0.color.red),\($0.color.green),\($0.color.blue),\($0.intensity)"
        })

        #expect(states.count == 64)
        #expect(signatures.count == 64)
        #expect(states[0].intensity == 3)
        #expect(states[16].intensity == 2)
        #expect(states[32].intensity == 1)
        #expect(states[48].intensity == 0)
    }

    @Test("Out-of-range indices have a deterministic fallback")
    func paletteFallbackIsStable() {
        #expect(
            InstrumentLightGuidePalette.color(forInstrumentIndex: -1)
                == InstrumentLightGuidePalette.color(forInstrumentIndex: 0)
        )
        #expect(
            InstrumentLightGuidePalette.color(forInstrumentIndex: 64)
                == InstrumentLightGuidePalette.color(forInstrumentIndex: 0)
        )
    }

    @Test("Single voices retain their exact instrument color")
    func singleVoiceUsesPaletteDirectly() {
        let frame = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 17),
        ])

        #expect(frame.keyColors[60] == InstrumentLightGuidePalette.color(forInstrumentIndex: 17))
    }

    @Test("Collisions mix independently of voice order and duplicate channels")
    func collisionMixIsStable() {
        let first = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 0),
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 1),
        ])
        let reordered = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 1),
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 0),
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 0),
        ])

        #expect(first == reordered)
    }

    @Test("Complementary full-brightness colors mix to hardware white")
    func complementaryColorsMixToWhite() {
        let frame = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 0),
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 1),
        ])
        let mixed = frame.keyColors[60]

        #expect(mixed?.color == ControlRGB(red: 0xff, green: 0xff, blue: 0xff))
        #expect(mixed?.intensity == 2)
    }

    @Test("Different notes remain independent")
    func notesRemainIndependent() {
        let frame = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 2),
            ControlSurfaceTone(midiNote: 64, instrumentIndex: 3),
        ])

        #expect(frame.keyColors.count == 2)
        #expect(frame.keyColors[60] == InstrumentLightGuidePalette.color(forInstrumentIndex: 2))
        #expect(frame.keyColors[64] == InstrumentLightGuidePalette.color(forInstrumentIndex: 3))
    }

    @Test("Assigned colors replace the fallback hue while retaining bank intensity")
    func assignedColorKeepsBankIntensity() {
        let light = InstrumentLightGuidePalette.color(
            forInstrumentIndex: 17,
            assignedColor: .mint
        )
        let rgb = InstrumentColor.mint.rgb

        #expect(light.color == ControlRGB(red: rgb.red, green: rgb.green, blue: rgb.blue))
        #expect(light.intensity == 2)
    }

    @Test("MIDI pad range mirrors onto physical performance pads")
    func padNotesUsePanelOrder() {
        let frame = ControlSurfaceLightGuideProjector.frame(for: [
            ControlSurfaceTone(midiNote: 36, instrumentIndex: 0),
            ControlSurfaceTone(midiNote: 51, instrumentIndex: 1),
            ControlSurfaceTone(midiNote: 60, instrumentIndex: 2),
        ])

        #expect(frame.padColors[0] == frame.keyColors[36])
        #expect(frame.padColors[15] == frame.keyColors[51])
        #expect(frame.padColors.count == 2)
    }

    @Test("Shifted pad root mirrors the selected sixteen-note window")
    func shiftedPadRootUsesPanelOrder() {
        let frame = ControlSurfaceLightGuideProjector.frame(
            for: [
                ControlSurfaceTone(midiNote: 60, instrumentIndex: 0),
                ControlSurfaceTone(midiNote: 75, instrumentIndex: 1),
                ControlSurfaceTone(midiNote: 51, instrumentIndex: 2),
            ],
            padRootMIDINote: 60
        )

        #expect(frame.padColors[0] == frame.keyColors[60])
        #expect(frame.padColors[15] == frame.keyColors[75])
        #expect(frame.padColors.count == 2)
    }

    @Test("Instrument button activity is opt-in and uses assigned colors at full brightness")
    func instrumentButtonActivityIsOptional() {
        let tones = [ControlSurfaceTone(midiNote: 36, instrumentIndex: 9)]
        let disabled = ControlSurfaceLightGuideProjector.frame(for: tones)
        let enabled = ControlSurfaceLightGuideProjector.frame(
            for: tones,
            instrumentColors: Array(repeating: nil, count: 9) + [.rose],
            includeInstrumentButtonActivity: true
        )
        let rgb = InstrumentColor.rose.rgb

        #expect(disabled.activeInstrumentColors.isEmpty)
        #expect(enabled.activeInstrumentColors[9] == ControlLightGuideColor(
            color: ControlRGB(red: rgb.red, green: rgb.green, blue: rgb.blue),
            intensity: 3
        ))
    }
}
