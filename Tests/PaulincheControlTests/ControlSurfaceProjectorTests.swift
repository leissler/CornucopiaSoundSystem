import XCTest
import PaulincheCore
@testable import PaulincheControl

final class ControlSurfaceProjectorTests: XCTestCase {
    func testSurfaceSceneChromeDecodesLegacyPayloadWithoutLampColors() throws {
        let data = Data(
            #"{"title":"Legacy","lamps":["play","dim"]}"#.utf8
        )

        let chrome = try JSONDecoder().decode(SurfaceSceneChrome.self, from: data)

        XCTAssertEqual(chrome.title, "Legacy")
        XCTAssertEqual(chrome.lamps[.play], .dim)
        XCTAssertTrue(chrome.lampColors.isEmpty)
        XCTAssertTrue(chrome.shiftLampColors.isEmpty)
        XCTAssertNil(chrome.heldCommandLayer)
        XCTAssertNil(chrome.noteInputOctave)
        XCTAssertTrue(chrome.padColors.isEmpty)
    }

    func testSurfaceUIStateDecodesLegacyPayloadWithoutCountInFlag() throws {
        let data = Data(
            #"{"mode":"pattern","patternChannelPage":1,"instrumentScrollOffset":2,"canUndo":true,"canRedo":false,"isFixedVelocityEnabled":true}"#.utf8
        )

        let state = try JSONDecoder().decode(SurfaceUIState.self, from: data)

        XCTAssertEqual(state.mode, .pattern)
        XCTAssertEqual(state.patternChannelPage, 1)
        XCTAssertEqual(state.instrumentScrollOffset, 2)
        XCTAssertTrue(state.canUndo)
        XCTAssertFalse(state.canRedo)
        XCTAssertTrue(state.isFixedVelocityEnabled)
        XCTAssertEqual(state.auditionVoiceMode, .polyphonic)
        XCTAssertEqual(state.performancePadMode, .chromaticMonophonic)
        XCTAssertTrue(state.performancePadVelocities.isEmpty)
        XCTAssertEqual(state.noteInputOctave, 2)
        XCTAssertFalse(state.isCountingIn)
    }

    func testSurfaceControlsDecodeLegacyPayloadWithoutSelectionAndEnabledState() throws {
        let softKey = try JSONDecoder().decode(
            SurfaceSoftKey.self,
            from: Data(#"{"index":2,"label":"INIT","isEnabled":true}"#.utf8)
        )
        let parameter = try JSONDecoder().decode(
            SurfaceParameter.self,
            from: Data(#"{"label":"RATE","value":"4.0Hz","isFocused":false}"#.utf8)
        )

        XCTAssertFalse(softKey.isSelected)
        XCTAssertTrue(parameter.isEnabled)
    }

    func testFrameHasStatusAndEightCells() {
        var state = PaulincheAppState()
        state.song.title = "Surface Test"
        state.playback.isPlaying = true
        state.playback.isMetronomeEnabled = true

        let frame = ControlSurfaceProjector.frame(for: state)

        XCTAssertEqual(frame.status.top, "Surface Test")
        XCTAssertEqual(frame.cells.count, 8)
        XCTAssertEqual(frame.lamps[.play], .on)
        XCTAssertEqual(frame.lamps[.metronome], .on)
    }

    func testPatternSurfaceSceneCarriesSemanticContent() {
        var state = PaulincheAppState()
        state.song.title = "Semantic Test"
        state.song.instruments = [
            .sample(SampleInstrument(
                name: "Snare",
                metadata: SampleMetadata(frameCount: 4_410, sampleRate: 44_100, channelCount: 1),
                frames: [0, 0.5, -0.5, 0]
            )),
        ]
        state.cursor.row = 12
        state.cursor.channel = 2
        state.cursor.field = .instrument
        state.song.patterns[0].rows[12].cells[2] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 53,
            effect: EffectCommand(code: "F", argument: 0x06)
        )

        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        XCTAssertEqual(scene.id, .tracker)
        XCTAssertEqual(scene.mode, .pattern)
        XCTAssertEqual(scene.chrome.title, "Semantic Test")
        XCTAssertEqual(scene.chrome.subtitle, "POS 01/01 INST")
        XCTAssertEqual(scene.chrome.noteInputOctave, 2)
        XCTAssertEqual(scene.chrome.softKeys.map(\.label), ["CLEAR", "SEL CLR", "NUDGE+", "NUDGE-", "OCT+", "OCT-", "STEP-", "STEP+"])
        XCTAssertEqual(scene.chrome.softKeys[0].commandID, .clearCell)
        XCTAssertEqual(scene.chrome.softKeys[2].commandID, .nudgeCellRows)
        XCTAssertEqual(scene.chrome.softKeys[2].integerPayload, 1)
        XCTAssertEqual(scene.chrome.softKeys[5].commandID, .transposeFocusedNotes)
        XCTAssertEqual(scene.chrome.softKeys[5].integerPayload, -12)
        XCTAssertEqual(scene.chrome.shiftSoftKeys.map(\.label), ["CONT"])
        XCTAssertEqual(scene.chrome.shiftSoftKeys[0].index, 7)
        XCTAssertEqual(scene.chrome.shiftSoftKeys[0].commandID, .applyPatternContinuation)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.trigger, .pattern)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.title, "Pattern Commands")
        XCTAssertEqual(
            scene.chrome.heldCommandLayer?.commands.map(\.label),
            ["DUP", "ROWS-", "ROWS+", "CLEAR", "ROT UP", "ROT DN", "OCT-", "OCT+"]
        )
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[4].commandID, .rotateCurrentPatternRows)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[4].integerPayload, -1)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[6].commandID, .transposeCurrentPattern)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[6].integerPayload, -12)
        guard case let .pattern(pattern) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertEqual(pattern.rowIndex, 12)
        XCTAssertEqual(pattern.fieldLabel, "INST")
        XCTAssertFalse(pattern.rows.isEmpty)
        XCTAssertTrue(pattern.rows.contains { $0.index == 12 })
        XCTAssertEqual(pattern.channels[2].label, "CHANNEL 3")
        XCTAssertTrue(pattern.channels[2].isSelected)
        XCTAssertEqual(pattern.editParameters[1].label, "INST")
        XCTAssertTrue(pattern.editParameters[1].isFocused)
        XCTAssertEqual(pattern.rowInfo?.map(\.kind), [.instrument, .volume, .effect])
        XCTAssertEqual(pattern.rowInfo?[0].value, "01  Snare")
        XCTAssertEqual(pattern.rowInfo?[1].value, "53 / 64")
        XCTAssertEqual(pattern.rowInfo?[2].value, "F06  Set speed")
        XCTAssertEqual(pattern.rowInfo?[2].detail, "6 ticks per row; song groove can override this")
        XCTAssertEqual(
            pattern.rows.first { $0.index == 12 }?.channelCells[2].volume,
            "53"
        )
    }

    func testNoteInputOctaveIsClampedAndProjectedIntoEveryScene() {
        let state = PaulincheAppState()
        for mode in [SurfaceSceneMode.pattern, .song] {
            let scene = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: state,
                    uiState: SurfaceUIState(mode: mode, noteInputOctave: 99)
                )
            )
            XCTAssertEqual(scene.chrome.noteInputOctave, 7)
        }
    }

    func testInstrumentShortcutsPublishTwoColoredBanksAndSelectedBrightness() {
        var state = PaulincheAppState()
        state.song.instruments = (0..<16).map { index in
            .wavetable(WavetableInstrument(name: "Instrument \(index + 1)"))
        }
        state.song.instruments[0].color = .mint
        state.song.instruments[10].color = .rose
        state.selectedInstrument = 10

        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )

        XCTAssertEqual(scene.chrome.lamps[.instrument1], .dim)
        XCTAssertEqual(scene.chrome.lamps[.instrument8], .dim)
        XCTAssertEqual(scene.chrome.shiftLamps[.instrument1], .dim)
        XCTAssertEqual(scene.chrome.shiftLamps[.instrument3], .on)
        XCTAssertEqual(
            scene.chrome.lampColors[.instrument1],
            InstrumentLightGuidePalette.color(forInstrumentIndex: 0, assignedColor: .mint).color
        )
        XCTAssertEqual(
            scene.chrome.shiftLampColors[.instrument3],
            InstrumentLightGuidePalette.color(forInstrumentIndex: 10, assignedColor: .rose).color
        )
    }

    func testMissingInstrumentShortcutsAreDarkAndColorless() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableInstrument(name: "Only")),
        ]
        state.selectedInstrument = 0

        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )

        XCTAssertEqual(scene.chrome.lamps[.instrument1], .on)
        XCTAssertEqual(scene.chrome.lamps[.instrument2], .off)
        XCTAssertEqual(scene.chrome.shiftLamps[.instrument1], .off)
        XCTAssertNil(scene.chrome.lampColors[.instrument2])
        XCTAssertNil(scene.chrome.shiftLampColors[.instrument1])
    }

    func testPatternRowInfoExplainsEffectParameters() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(
            effect: EffectCommand(code: "4", argument: 0x35)
        )

        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        guard case let .pattern(pattern) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }

        XCTAssertEqual(pattern.rowInfo?[2].value, "435  Vibrato")
        XCTAssertEqual(pattern.rowInfo?[2].detail, "Pitch wobble · speed 3 · depth 5")
    }

    func testPatternRowInfoExplainsCommonTrackerEffectFamilies() {
        let cases: [(EffectCommand, String, String)] = [
            (EffectCommand(code: "0", argument: 0x47), "047  Arpeggio", "Cycles the note, +4 and +7 semitones"),
            (EffectCommand(code: "A", argument: 0x03), "A03  Volume slide", "Volume -3 per tick"),
            (EffectCommand(code: "B", argument: 0x02), "B02  Position jump", "Continues at order index 2, row 0"),
            (EffectCommand(code: "D", argument: 0x12), "D12  Pattern break", "Continues at row 12 of the next order"),
            (EffectCommand(code: "E", argument: 0xC3), "EC3  Note cut", "Cuts the note at tick 3 · host only"),
            (EffectCommand(code: "F", argument: 125), "F7D  Set tempo", "125 BPM · host only on Amiga OCS"),
            (.preciseTonePortamento(rate: 0.26), "G61  Precise glide", "Native legato glide · 0.260 periods per tick · OCS live"),
            (.rhythmicGate(multiplier: 3, mask: 0b101), "H35  Fast rhythmic gate", "Native 3× gate · row mask 5 · OCS live"),
            (.nativeNoteOff(releaseSeconds: 0.2), "I0A  Paulinche note off", "Native release · 10 OCS ticks · host envelope + OCS live"),
        ]

        for (effect, expectedValue, expectedDetail) in cases {
            var state = PaulincheAppState()
            state.song.patterns[0].rows[0].cells[0] = PatternCell(effect: effect)
            let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
            guard case let .pattern(pattern) = scene.content else {
                return XCTFail("Expected pattern scene content")
            }
            XCTAssertEqual(pattern.rowInfo?[2].value, expectedValue)
            XCTAssertEqual(pattern.rowInfo?[2].detail, expectedDetail)
        }
    }

    func testPausedTransportLeavesBothHardwareTransportLampsDimmed() {
        var state = PaulincheAppState()
        state.playback.isPaused = true

        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        XCTAssertEqual(scene.chrome.lamps[.play], .dim)
        XCTAssertEqual(scene.chrome.lamps[.stop], .dim)
    }

    func testSongModeProjectsArrangementContent() {
        var state = PaulincheAppState()
        state.song.title = "Arr Test"
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        _ = Arranger.appendEmptyPattern(afterOrder: 1, in: &state.song)
        state.song.orders[1].repeatCount = 3
        state.cursor.order = 1

        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )

        XCTAssertEqual(scene.mode, .song)
        XCTAssertEqual(scene.chrome.subtitle, "ORD 02/03")
        XCTAssertTrue(scene.chrome.softKeys.isEmpty)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.trigger, .scene)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.title, "Arrangement Commands")
        XCTAssertEqual(
            scene.chrome.heldCommandLayer?.commands.map(\.index),
            [0, 1, 2, 3, 4, 5, 7]
        )
        XCTAssertEqual(
            scene.chrome.heldCommandLayer?.commands.map(\.label),
            ["NEW", "DUP", "REUSE", "CLEAR", "MOVE-", "MOVE+", "DEL POS"]
        )
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[0].commandID, .appendPattern)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[2].commandID, .reuseCurrentPattern)
        XCTAssertEqual(scene.chrome.heldCommandLayer?.commands[6].commandID, .deleteCurrentOrder)
        guard case let .song(arrangement) = scene.content else {
            return XCTFail("Expected song scene content")
        }
        XCTAssertEqual(arrangement.orders.count, 3)
        XCTAssertEqual(arrangement.selectedOrderIndex, 1)
        XCTAssertEqual(arrangement.orders[1].repeatCount, 3)
        // The right screen previews the selected order's real pattern grid.
        XCTAssertFalse(arrangement.previewRows.isEmpty)
        XCTAssertFalse(arrangement.previewChannels.isEmpty)
        XCTAssertEqual(arrangement.editParameters.map(\.label), ["PATTERN", "REPEAT", "LEN", "POS"])
    }

    func testSceneAndPatternLampsReflectTheActiveMode() {
        let state = PaulincheAppState()

        let song = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .song))
        )
        XCTAssertEqual(song.chrome.lamps[.scene], .on)
        XCTAssertEqual(song.chrome.lamps[.pattern], .dim)

        let pattern = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state, uiState: SurfaceUIState(mode: .pattern))
        )
        XCTAssertEqual(pattern.chrome.lamps[.pattern], .on)
        XCTAssertEqual(pattern.chrome.lamps[.scene], .dim)

        for projected in [song, pattern] {
            XCTAssertEqual(
                Set(projected.navigation.lampStates.keys),
                Set(ControlSurfaceSceneButton.allCases.map(\.lampName))
            )
            for button in ControlSurfaceSceneButton.allCases {
                let expected: ControlLampState = if button == projected.navigation.active {
                    .on
                } else if projected.navigation.available.contains(button) {
                    .dim
                } else {
                    .off
                }
                XCTAssertEqual(projected.chrome.lamps[button.lampName], expected, "Wrong \(button.rawValue) lamp")
            }
        }
    }

    func testPatternSceneAdvertisesTheClearAction() {
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )

        XCTAssertEqual(scene.chrome.lamps[.clear], .dim)
        XCTAssertEqual(scene.chrome.shiftLamps[.clear], .dim)
    }

    func testAuditionModeLampTracksAllKeyModesAcrossScenes() {
        let state = PaulincheAppState()
        for mode in [SurfaceSceneMode.pattern, .song, .instrument, .scope] {
            let monophonic = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: state,
                    uiState: SurfaceUIState(mode: mode, auditionVoiceMode: .monophonic)
                )
            )
            let polyphonic = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: state,
                    uiState: SurfaceUIState(mode: mode, auditionVoiceMode: .polyphonic)
                )
            )
            let arpeggio = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: state,
                    uiState: SurfaceUIState(mode: mode, auditionVoiceMode: .arpeggio)
                )
            )

            XCTAssertEqual(monophonic.chrome.lamps[.auditionMode], .dim)
            XCTAssertEqual(polyphonic.chrome.lamps[.auditionMode], .on)
            XCTAssertEqual(arpeggio.chrome.lamps[.auditionMode], .blink)
        }
    }

    func testPerformancePadModeTransitionsKeepPolyphonyOnTheShiftGesture() {
        XCTAssertEqual(PerformancePadMode.chromaticMonophonic.normalPressTarget, .drumKit)
        XCTAssertEqual(PerformancePadMode.drumKit.normalPressTarget, .chromaticMonophonic)
        XCTAssertEqual(PerformancePadMode.chromaticPolyphonic.normalPressTarget, .drumKit)
        XCTAssertEqual(PerformancePadMode.chromaticMonophonic.shiftedPressTarget, .chromaticPolyphonic)
        XCTAssertEqual(PerformancePadMode.drumKit.shiftedPressTarget, .chromaticPolyphonic)
        XCTAssertEqual(PerformancePadMode.chromaticPolyphonic.shiftedPressTarget, .chromaticMonophonic)
    }

    func testDrumKitPadsIdleInInstrumentColorsAndHitsIncreaseBrightness() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .sample(SampleInstrument(
                name: "Kick",
                color: .mint,
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1)
            )),
            .sample(SampleInstrument(
                name: "Snare",
                color: .rose,
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1)
            )),
        ]
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(
                    performancePadMode: .drumKit,
                    performancePadVelocities: [1: 127]
                )
            )
        )

        XCTAssertEqual(scene.chrome.padColors.count, 2)
        XCTAssertEqual(scene.chrome.padColors[0]?.intensity, 0)
        XCTAssertEqual(scene.chrome.padColors[1]?.intensity, 3)
        XCTAssertEqual(scene.chrome.padColors[0]?.color, InstrumentLightGuidePalette.color(forInstrumentIndex: 0, assignedColor: .mint).color)
        XCTAssertEqual(scene.chrome.padColors[1]?.color, InstrumentLightGuidePalette.color(forInstrumentIndex: 1, assignedColor: .rose).color)
        XCTAssertEqual(scene.chrome.lamps[.padMode], .on)
        XCTAssertEqual(scene.chrome.shiftLamps[.padMode], .dim)
    }

    func testChromaticPadsStayDarkUntilVelocityColoredActivity() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .sample(SampleInstrument(
                name: "Lead",
                color: .cyan,
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1)
            )),
        ]
        state.selectedInstrument = 0

        let idle = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )
        XCTAssertTrue(idle.chrome.padColors.isEmpty)

        let active = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(
                    performancePadMode: .chromaticPolyphonic,
                    performancePadVelocities: [2: 1, 3: 64, 4: 127]
                )
            )
        )
        XCTAssertEqual(active.chrome.padColors[2]?.intensity, 1)
        XCTAssertEqual(active.chrome.padColors[3]?.intensity, 2)
        XCTAssertEqual(active.chrome.padColors[4]?.intensity, 3)
        XCTAssertTrue(active.chrome.padColors.values.allSatisfy { $0.color == active.chrome.padColors[2]?.color })
        XCTAssertEqual(active.chrome.lamps[.padMode], .dim)
        XCTAssertEqual(active.chrome.shiftLamps[.padMode], .on)
    }

    func testChromaticPadHitUsesCurrentCellInstrumentWhenNoInstrumentIsSelected() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .sample(SampleInstrument(
                name: "Lead",
                color: .cyan,
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1)
            )),
        ]
        state.selectedInstrument = nil
        state.setCell(PatternCell(instrument: 0))

        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(performancePadVelocities: [0: 100])
            )
        )

        XCTAssertEqual(
            scene.chrome.padColors[0]?.color,
            InstrumentLightGuidePalette.color(forInstrumentIndex: 0, assignedColor: .cyan).color
        )
    }

    func testPatternSurfaceSceneCarriesLocalUIState() {
        var state = PaulincheAppState()
        state.cursor.row = 8
        let context = ControlSurfaceProjectionContext(
            state: state,
            uiState: SurfaceUIState(patternChannelPage: 1)
        )

        let scene = ControlSurfaceProjector.surfaceScene(for: context)

        guard case let .pattern(pattern) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertEqual(pattern.rowIndex, 8)
        XCTAssertEqual(pattern.visibleRowStart, 2)
        XCTAssertEqual(pattern.channelPage, 1)
        XCTAssertEqual(pattern.rows.first?.index, 2)
        XCTAssertEqual(pattern.rows.count, ControlSurfaceProjector.visiblePatternRowCount)
        XCTAssertEqual(ControlSurfaceProjector.frame(for: context), ControlSurfaceProjector.frame(for: scene))
        XCTAssertEqual(ControlSurfaceProjector.frame(for: context).cells[0].top, "CHANNEL 5")
    }

    func testPatternWindowCentersCursorAndClampsAtEdges() {
        var state = PaulincheAppState()
        state.cursor.row = 0
        var scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        guard case let .pattern(top) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertEqual(top.visibleRowStart, 0)

        state.cursor.row = 32
        scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        guard case let .pattern(middle) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertEqual(middle.visibleRowStart, 32 - ControlSurfaceProjector.visiblePatternRowCount / 2)

        state.cursor.row = 63
        scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        guard case let .pattern(bottom) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertEqual(bottom.visibleRowStart, 64 - ControlSurfaceProjector.visiblePatternRowCount)
    }

    func testPatternSurfaceSceneCarriesChannelMuteAndSoloState() {
        var state = PaulincheAppState()
        state.cursor.channel = 2
        state.playback.mutedChannels = [1]
        state.playback.soloedChannels = [2]

        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        guard case let .pattern(pattern) = scene.content else {
            return XCTFail("Expected pattern scene content")
        }
        XCTAssertTrue(pattern.channels[1].isMuted)
        XCTAssertTrue(pattern.channels[2].isSoloed)
        XCTAssertTrue(pattern.channels[2].isSelected)
    }

    func testSurfaceSoftKeyResolverReturnsCommandActionPayload() {
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: PaulincheAppState()))

        let action = SurfaceSoftKeyResolver.action(for: 4, in: scene)

        XCTAssertEqual(action?.commandID, .transposeFocusedNotes)
        XCTAssertEqual(action?.payload, .integer(12))
    }

    func testSurfaceCommandActionExecutesThroughCommandLayer() {
        var state = PaulincheAppState()
        state.stepSize = 1
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        let action = SurfaceSoftKeyResolver.action(for: 7, in: scene)
        action?.execute(state: &state)

        XCTAssertEqual(state.stepSize, 2)
    }

    func testHeldCommandResolverUsesWholePatternPayloadInsteadOfBaseSoftKey() {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        let action = SurfaceSoftKeyResolver.action(for: 6, layer: .command, in: scene)

        XCTAssertEqual(action?.commandID, .transposeCurrentPattern)
        XCTAssertEqual(action?.payload, .integer(-12))
    }

    func testTrackerSceneIsDefaultWhenNoContextOverridesIt() {
        let context = ControlSurfaceProjectionContext(state: PaulincheAppState())

        XCTAssertEqual(ControlSurfaceProjector.activeScene(in: context).id, .tracker)
    }

    func testInstrumentEditorFrameShowsSampleEditControls() {
        let sample = SampleInstrument(
            name: "Kick",
            metadata: SampleMetadata(frameCount: 100, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 100),
            rootNote: Note(.c, octave: 4),
            fineTuneCents: -7,
            outputLevel: 0.75,
            startOffsetFrame: 12,
            loop: SampleLoop(startFrame: 24, endFrame: 80)
        )
        let frame = ControlSurfaceProjector.frame(
            for: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 2,
                instrument: .sample(sample),
                playheadProgress: 0.5,
                canUndo: true
            )
        )

        XCTAssertEqual(frame.status.top, "Kick")
        XCTAssertEqual(frame.status.bottom, "EDIT 03 SAMPLE")
        XCTAssertEqual(frame.cells.map(\.top), ["LOOP ST", "LOOP END", "START", "END", "LEVEL", "FINE", "ROOT", ""])
        XCTAssertEqual(frame.cells[0].bottom, "24")
        XCTAssertEqual(frame.cells[1].bottom, "80")
        XCTAssertEqual(frame.cells[2].bottom, "12")
        XCTAssertEqual(frame.cells[4].bottom, "75%")
        XCTAssertEqual(frame.cells[5].bottom, "-7ct")
        XCTAssertEqual(frame.cells[6].bottom, "C-4")
        XCTAssertEqual(frame.lamps[.play], .off)
        XCTAssertEqual(frame.lamps[.stop], .off)
        XCTAssertEqual(frame.lamps[.loop], .on)
        XCTAssertEqual(frame.lamps[.undo], .dim)
    }

    func testInstrumentEditorSceneCarriesWaveformAndLoopMarkers() {
        let frames = (0..<1_000).map { Float(sin(Double($0) * 0.1)) }
        let sample = SampleInstrument(
            name: "Kick",
            color: .magenta,
            metadata: SampleMetadata(frameCount: frames.count, sampleRate: 8_363, channelCount: 1),
            frames: frames,
            startOffsetFrame: 100,
            loop: SampleLoop(startFrame: 250, endFrame: 750)
        )
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 0,
                instrument: .sample(sample)
            )
        )

        let scene = ControlSurfaceProjector.surfaceScene(for: context)
        guard case let .instrument(instrument) = scene.content else {
            return XCTFail("Expected instrument scene content")
        }
        XCTAssertEqual(instrument.waveform.maxima.count, ControlSurfaceProjector.surfaceWaveformColumns)
        XCTAssertEqual(instrument.waveform.minima.count, instrument.waveform.maxima.count)
        XCTAssertEqual(instrument.loopStartFraction ?? 0, 0.25, accuracy: 0.01)
        XCTAssertEqual(instrument.loopEndFraction ?? 0, 0.75, accuracy: 0.01)
        XCTAssertEqual(instrument.markerFractions.first ?? 0, 0.1, accuracy: 0.01)
        XCTAssertEqual(instrument.infoLines.first, "1000 FRAMES · 8363 HZ")
        XCTAssertEqual(instrument.instrumentColor, .magenta)
        XCTAssertEqual(
            scene.chrome.softKeys,
            [
                SurfaceSoftKey(index: 4, label: "NORM", isEnabled: true),
                SurfaceSoftKey(index: 5, label: "REV", isEnabled: true),
                SurfaceSoftKey(index: 6, label: "FADE", isEnabled: true),
                SurfaceSoftKey(index: 7, label: "TRIM", isEnabled: false),
            ]
        )
    }

    func testInstrumentEditorSceneCarriesInputCaptureOverlay() {
        let sample = SampleInstrument(
            name: "Bass",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 64)
        )
        let overlay = SurfaceInputCaptureOverlay(
            title: "MIDI Input",
            prompt: "Play a key to set the tuning root.",
            capturedValue: "C-4"
        )
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .sample(sample),
                    inputCaptureOverlay: overlay
                )
            )
        )

        XCTAssertEqual(scene.chrome.inputCaptureOverlay, overlay)
    }

    func testInstrumentEditorSurfaceSceneDownProjectsToFrame() {
        let sample = SampleInstrument(
            name: "Snare",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 64),
            rootNote: Note(.d, octave: 4),
            outputLevel: 0.5
        )
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 1,
                instrument: .sample(sample)
            )
        )

        let scene = ControlSurfaceProjector.surfaceScene(for: context)
        let frame = ControlSurfaceProjector.frame(for: scene)

        XCTAssertEqual(scene.id, .instrumentEditor)
        XCTAssertEqual(scene.mode, .instrument)
        XCTAssertEqual(frame, ControlSurfaceProjector.frame(for: context))
        guard case let .instrument(instrument) = scene.content else {
            return XCTFail("Expected instrument scene content")
        }
        XCTAssertEqual(instrument.kind, .sample)
        XCTAssertEqual(instrument.name, "Snare")
        XCTAssertEqual(instrument.parameters.map(\.label), ["LOOP ST", "LOOP END", "START", "END", "LEVEL", "FINE", "ROOT", ""])
    }

    func testWavetableInstrumentEditorProjectsEveryHardwarePage() {
        var wavetable = WavetableInstrument(
            name: "Pulse Lab",
            waveform: .pulse,
            frameCount: 8,
            frameSize: 64,
            outputLevel: 0.8,
            duty: 0.4
        )
        wavetable.timbre.filter.isEnabled = true
        wavetable.timbre.filter.poleCount = 4
        wavetable.synthProgram.vibrato.isEnabled = true
        wavetable.synthProgram.vibrato.beatSyncPeriod = 0.5
        wavetable.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 8_000, channelCount: 1),
            frames: Array(repeating: 0.5, count: 64)
        )

        let expectedLabels: [SurfaceWavetableEditorPage: [String]] = [
            .source: ["WAVE", "BASE", "DUTY", "FRAMES", "SIZE", "OCTAVE", "FINE", ""],
            .attack: ["SAMPLE", "LEVEL", "ROOT", "FINE", "START", "END", "HANDOFF", ""],
            .performance: ["PITCH", "VOLUME", "WAVE PH", "BANK ST", "SCAN PH", "", "", ""],
            .filterBank: ["TYPE", "SLOPE", "CUT ST", "CUT END", "RESON", "", "", ""],
            .ringAndSweep: ["HARM", "DEPTH", "ACROSS", "", "START", "END", "TIME", "MODE"],
            .pwm: ["SHAPE", "RATE", "SYNC", "DEPTH", "DELAY", "FADE", "", ""],
            .vibrato: ["SHAPE", "RATE", "SYNC", "DEPTH", "DELAY", "FADE", "", ""],
            .frameScan: ["SHAPE", "RATE", "SYNC", "DEPTH", "DELAY", "FADE", "", ""],
            .tremolo: ["SHAPE", "RATE", "SYNC", "DEPTH", "DELAY", "FADE", "", ""],
            .stepSequence: ["STEP", "PITCH", "VOLUME", "TICKS", "LOOP", "FROM", "LENGTH", "ENABLED"],
            .envelopes: ["ATTACK", "DECAY", "SUSTAIN", "RELEASE", "P START", "P END", "P TIME", ""],
        ]

        for page in SurfaceWavetableEditorPage.allCases {
            let scene = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: PaulincheAppState(),
                    instrumentEditor: ControlSurfaceInstrumentEditorContext(
                        instrumentIndex: 0,
                        instrument: .wavetable(wavetable),
                        wavetablePage: page
                    )
                )
            )
            guard case let .instrument(instrument) = scene.content else {
                return XCTFail("Expected instrument scene content")
            }
            XCTAssertEqual(instrument.wavetablePage, page)
            XCTAssertEqual(instrument.parameters.map(\.label), expectedLabels[page])
            XCTAssertEqual(scene.chrome.lamps[.pageLeft], page == .source ? .off : .dim)
            XCTAssertEqual(scene.chrome.lamps[.pageRight], page == .stepSequence ? .off : .dim)
            XCTAssertTrue(scene.chrome.subtitle.contains("\(page.index + 1)/\(SurfaceWavetableEditorPage.allCases.count)"))
        }
    }

    func testHybridTimelineProjectsAttackBodyCrossfadeAndSegmentedPlayhead() throws {
        var wavetable = WavetableInstrument(
            name: "Hybrid",
            waveform: .pulse,
            frameCount: 8,
            frameSize: 64
        )
        wavetable.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 80, sampleRate: 8_000, channelCount: 1),
            frames: (0..<80).map { Float(sin(Double($0) * 0.19)) },
            startOffsetFrame: 8,
            endFrame: 72,
            crossfadeCycles: 2
        )

        let attackScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    attackPlayheadProgress: 0.25,
                    wavetablePage: .attack
                )
            )
        )
        guard case let .instrument(attackInstrument) = attackScene.content,
              let attackTimeline = attackInstrument.hybridTimeline,
              let attack = wavetable.attack
        else { return XCTFail("Expected hybrid instrument timeline") }

        XCTAssertFalse(attackTimeline.attackWaveform.isEmpty)
        XCTAssertFalse(attackTimeline.bodyWaveform.isEmpty)
        XCTAssertEqual(attackTimeline.bodyFrameCount, 8)
        XCTAssertEqual(attackTimeline.attackStartFraction, 0.1, accuracy: 0.0001)
        XCTAssertEqual(attackTimeline.attackEndFraction, 0.9, accuracy: 0.0001)
        XCTAssertEqual(
            attackTimeline.crossfadeFraction,
            attack.crossfadeFraction(atBodyMIDINote: Double(Note(.c, octave: 4).midiNote)),
            accuracy: 0.0001
        )
        XCTAssertEqual(attackTimeline.playheadSegment, .attack)
        XCTAssertEqual(attackTimeline.playheadProgress, 0.25)

        let bodyScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    playheadProgress: 0.625,
                    wavetablePage: .filterBank
                )
            )
        )
        guard case let .instrument(bodyInstrument) = bodyScene.content,
              let bodyTimeline = bodyInstrument.hybridTimeline
        else { return XCTFail("Expected hybrid instrument timeline") }
        XCTAssertEqual(bodyTimeline.playheadSegment, .body)
        XCTAssertEqual(bodyTimeline.playheadProgress, 0.625)
    }

    func testWavetableHardwareSoftKeysExposeFastSoundDesignActions() {
        var wavetable = WavetableInstrument(name: "Wave", waveform: .pulse, frameCount: 8)
        wavetable.synthProgram.vibrato.isEnabled = true
        wavetable.synthProgram.vibrato.beatSyncPeriod = 0.5
        let source = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    wavetablePage: .source
                )
            )
        )
        XCTAssertEqual(source.chrome.softKeys.map(\.index), [0, 1, 2, 6, 7])
        XCTAssertEqual(source.chrome.softKeys.map(\.label), ["PULSE", "SAW", "TRI", "INIT", "RANDOM"])
        XCTAssertTrue(source.chrome.softKeys[0].isSelected)

        let vibrato = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    wavetablePage: .vibrato
                )
            )
        )
        XCTAssertEqual(vibrato.chrome.softKeys.map(\.label), ["VIBRATO", "INIT", "RANDOM"])
        XCTAssertTrue(vibrato.chrome.softKeys[0].isSelected)
        guard case let .instrument(instrument) = vibrato.content else {
            return XCTFail("Expected instrument scene content")
        }
        XCTAssertFalse(instrument.parameters[1].isEnabled, "RATE is bypassed while beat sync is active")
    }

    func testCustomWavetableKeepsMacDrawingOutOfHardwareAndDisablesBankGenerators() {
        let wavetable = WavetableInstrument(name: "Drawn", waveform: .custom, frameCount: 8)
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    wavetablePage: .filterBank
                )
            )
        )
        guard case let .instrument(instrument) = scene.content else {
            return XCTFail("Expected instrument scene content")
        }
        XCTAssertTrue(instrument.parameters.allSatisfy { !$0.isEnabled })
        XCTAssertTrue(scene.chrome.softKeys.allSatisfy { !$0.isEnabled })
        XCTAssertTrue(instrument.infoLines.contains { $0.contains("CUSTOM BANK") })
    }

    func testInstrumentEditorsAdvertiseAllReachableModeButtons() {
        let instruments: [Instrument] = [
            .sample(SampleInstrument(
                name: "Sample",
                metadata: SampleMetadata(frameCount: 1, sampleRate: 44_100, channelCount: 1)
            )),
            .wavetable(WavetableInstrument(name: "Wave")),
        ]

        for instrument in instruments {
            let scene = ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(
                    state: PaulincheAppState(),
                    instrumentEditor: ControlSurfaceInstrumentEditorContext(
                        instrumentIndex: 0,
                        instrument: instrument
                    )
                )
            )

            XCTAssertEqual(scene.chrome.lamps[.plugin], .on)
            XCTAssertEqual(scene.chrome.lamps[.pattern], .dim)
            XCTAssertEqual(scene.chrome.lamps[.scene], .dim)
            XCTAssertEqual(scene.navigation.active, .plugin)
            XCTAssertEqual(
                Set(scene.navigation.lampStates.keys),
                Set(ControlSurfaceSceneButton.allCases.map(\.lampName))
            )
            for unavailable in [ControlSurfaceSceneButton.track, .browser, .mixer, .midi] {
                XCTAssertEqual(scene.chrome.lamps[unavailable.lampName], .off)
            }
        }
    }

    func testInstrumentEditorSceneOverridesDefaultTrackerScene() {
        let sample = SampleInstrument(
            name: "Lead",
            metadata: SampleMetadata(frameCount: 32, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 32)
        )
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 0,
                instrument: .sample(sample)
            )
        )

        XCTAssertEqual(ControlSurfaceProjector.activeScene(in: context).id, .instrumentEditor)
    }
}
