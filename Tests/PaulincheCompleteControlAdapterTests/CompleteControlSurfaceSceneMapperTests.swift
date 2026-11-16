import XCTest
import KompleteKontrol
import KontrolSurfaceKit2
@testable import PaulincheCompleteControlAdapter
import PaulincheControl
import PaulincheCore
import PaulincheSurfaceKit

private final class ShiftPressRecorder: @unchecked Sendable {
    var indices: [Int] = []
}

private final class OctaveSelectionRecorder: @unchecked Sendable {
    var octaves: [Int] = []
}

private final class CommandSelectionRecorder: @unchecked Sendable {
    var indices: [Int] = []
    var actions: [SurfaceCommandAction?] = []
}

@MainActor
private final class TransportEventRecorder {
    var events: [ControlSurfaceEvent] = []
}

final class CompleteControlSurfaceSceneMapperTests: XCTestCase {
    @MainActor
    func testConfirmationSceneOwnsBothDisplaysAndReportsHardwareResolution() async {
        var results: [ControlSurfaceConfirmationResult] = []
        let confirmation = ControlSurfaceConfirmation(
            title: "CLEAR PATTERN",
            message: ["Do you really want to clear", "Pattern 1?"],
            confirmTitle: "Yes, clear",
            confirmDetail: "Length and arrangement stay unchanged"
        )

        var scene = CompleteControlSurfaceAdapter.confirmationScene(confirmation) {
            results.append($0)
        }

        XCTAssertNotNil(scene.displays[0])
        XCTAssertNotNil(scene.displays[1])
        scene.bindings.jogCenter?()
        await Task.yield()
        XCTAssertEqual(results, [.confirmed])

        results.removeAll()
        scene = CompleteControlSurfaceAdapter.confirmationScene(confirmation) {
            results.append($0)
        }
        scene.bindings.buttonDown[.play]?()
        await Task.yield()
        XCTAssertEqual(results, [.dismissed])
    }

    func testPlaybackLightGuideMapsMIDINotesAndIntensityToPhysicalKeys() {
        let red = ControlRGB(red: 0xff, green: 0x00, blue: 0x00)
        let frame = ControlSurfaceLightGuideFrame(keyColors: [
            20: ControlLightGuideColor(color: red, intensity: 3),
            36: ControlLightGuideColor(color: red, intensity: 1),
            108: ControlLightGuideColor(color: red, intensity: 0),
        ])

        let s61 = CompleteControlSurfaceAdapter.lightGuideKeys(from: frame, deviceModel: .s61MK2)
        XCTAssertEqual(s61, [0: MK2LightGuideColor(color: KKRGB(red: 0xff, green: 0, blue: 0), intensity: 1)])

        let s88 = CompleteControlSurfaceAdapter.lightGuideKeys(from: frame, deviceModel: .s88MK2)
        XCTAssertEqual(s88[15], MK2LightGuideColor(color: KKRGB(red: 0xff, green: 0, blue: 0), intensity: 1))
        XCTAssertEqual(s88[87], MK2LightGuideColor(color: KKRGB(red: 0xff, green: 0, blue: 0), intensity: 0))
        XCTAssertEqual(s88.count, 2)

        XCTAssertTrue(
            CompleteControlSurfaceAdapter.lightGuideKeys(from: frame, deviceModel: nil).isEmpty
        )
    }

    func testPlaybackLightGuideMapsPerformancePadsWithoutAKeybed() {
        let cyan = ControlRGB(red: 0, green: 0xff, blue: 0xff)
        let frame = ControlSurfaceLightGuideFrame(padColors: [
            0: ControlLightGuideColor(color: cyan, intensity: 0),
            15: ControlLightGuideColor(color: cyan, intensity: 3),
        ])

        let pads = CompleteControlSurfaceAdapter.performancePadLights(from: frame)

        XCTAssertEqual(pads[0], MK2LightGuideColor(
            color: KKRGB(red: 0, green: 0xff, blue: 0xff),
            intensity: 0
        ))
        XCTAssertEqual(pads[15], MK2LightGuideColor(
            color: KKRGB(red: 0, green: 0xff, blue: 0xff),
            intensity: 3
        ))
    }

    func testOptionalInstrumentActivityUsesTheCorrectShiftBankAndPreservesMeters() {
        let red = ControlRGB(red: 0xff, green: 0, blue: 0)
        let cyan = ControlRGB(red: 0, green: 0xff, blue: 0xff)
        let overlays = CompleteControlSurfaceAdapter.realtimeLampOverlays(
            meterFrame: ControlSurfaceMeterFrame(
                style: .functionKeys,
                levels: [1, 0, 0, 0],
                peaks: [1, 0, 0, 0]
            ),
            lightGuideFrame: ControlSurfaceLightGuideFrame(activeInstrumentColors: [
                0: ControlLightGuideColor(color: red),
                10: ControlLightGuideColor(color: cyan),
            ]),
            touchPosition: nil
        )

        XCTAssertNotNil(overlays.base[.function1])
        XCTAssertNotNil(overlays.shift[.function1])
        XCTAssertEqual(overlays.base[.instrument1], .on(
            KKRGB(red: 0xff, green: 0, blue: 0),
            intensity: 3
        ))
        XCTAssertNil(overlays.base[.instrument3])
        XCTAssertEqual(overlays.shift[.instrument3], .on(
            KKRGB(red: 0, green: 0xff, blue: 0xff),
            intensity: 3
        ))
    }

    func testInstrumentButtonActivityClearsAfterAShortAttackFlash() async throws {
        let adapter = CompleteControlSurfaceAdapter()
        adapter.renderPlaybackLightGuide(ControlSurfaceLightGuideFrame(
            activeInstrumentColors: [
                2: ControlLightGuideColor(color: ControlRGB(red: 0xff, green: 0, blue: 0)),
            ]
        ))

        XCTAssertFalse(adapter.storedInstrumentActivityForTesting().isEmpty)
        try await Task.sleep(for: .milliseconds(160))
        XCTAssertTrue(adapter.storedInstrumentActivityForTesting().isEmpty)
    }

    func testMaschineMK3IdentityPublishesPadControllerCapabilities() {
        let nativeDeviceInfo = KKDeviceInfo(
            productID: MaschineMK3Protocol.productID,
            name: "MASCHINE MK3",
            family: .maschineMK3,
            keyCount: 0,
            padCount: 16,
            screenCount: 2,
            firmwareVersionRaw: 0x0146
        )
        let profile = KontrolDeviceProfile.productID(MaschineMK3Protocol.productID)

        let device = CompleteControlSurfaceAdapter.controlSurfaceDeviceInfo(
            nativeDeviceInfo: nativeDeviceInfo,
            profile: profile
        )

        XCTAssertEqual(device.name, "MASCHINE MK3")
        XCTAssertEqual(device.firmwareVersion, "1.4.6")
        XCTAssertEqual(device.capabilities.screenCount, 2)
        XCTAssertEqual(device.capabilities.keyCount, 0)
        XCTAssertEqual(device.capabilities.padCount, 16)
        XCTAssertFalse(device.capabilities.hasLightGuide)
        XCTAssertTrue(device.capabilities.hasTouchStrip)
        XCTAssertTrue(device.capabilities.hasNoteInput)

        let state = CompleteControlSurfaceAdapter.connectionState(
            from: .connected("test-client"),
            device: device
        )
        XCTAssertEqual(state.device, device)
        XCTAssertEqual(state.title, "MASCHINE MK3 connected")
        XCTAssertEqual(state.detail, "MASCHINE MK3 surface online, firmware 1.4.6")
    }

    func testHardwareOfflineStaysDistinctFromRetrying() {
        let offline = CompleteControlSurfaceAdapter.connectionState(
            from: .deviceOffline("hardware is off or unplugged; the daemon session stays registered")
        )
        XCTAssertEqual(offline, .hardwareOffline(message: "hardware is off or unplugged; the daemon session stays registered"))
        XCTAssertEqual(offline.title, "CompleteControl hardware off")
        XCTAssertFalse(offline.isConnected)

        let retrying = CompleteControlSurfaceAdapter.connectionState(
            from: .retrying("daemon idle heartbeat failed")
        )
        XCTAssertEqual(retrying.title, "CompleteControl retrying")
        XCTAssertNotEqual(offline, retrying)
    }

    func testKompleteKontrolIdentityRetainsKeybedCapabilities() {
        let nativeDeviceInfo = KKDeviceInfo(
            productID: UInt16(KompleteKontrolDeviceModel.s61MK2.productID),
            name: KompleteKontrolDeviceModel.s61MK2.name,
            family: .kompleteKontrolMK2,
            keyCount: KompleteKontrolDeviceModel.s61MK2.keyCount,
            padCount: 0,
            screenCount: 2,
            firmwareVersionRaw: 0x0100
        )
        let profile = KontrolDeviceProfile.productID(
            nativeDeviceInfo.productID,
            reportedKeyCount: UInt8(nativeDeviceInfo.keyCount)
        )

        let device = CompleteControlSurfaceAdapter.controlSurfaceDeviceInfo(
            nativeDeviceInfo: nativeDeviceInfo,
            profile: profile
        )

        XCTAssertEqual(device.name, "KOMPLETE KONTROL S61 MK2")
        XCTAssertEqual(device.capabilities.keyCount, 61)
        XCTAssertEqual(device.capabilities.padCount, 0)
        XCTAssertTrue(device.capabilities.hasLightGuide)
        XCTAssertTrue(device.capabilities.hasNoteInput)
    }

    @MainActor
    func testEveryRegisteredSceneButtonHasAGlobalHardwareBinding() {
        let adapter = CompleteControlSurfaceAdapter()
        var scene = MK2SurfaceScene2()

        adapter.installAppEventBindings(into: &scene)

        for button in [
            KKMK2ButtonLED.scene, .pattern, .track, .browser,
            .plugin, .mixer, .midi, .setup,
        ] {
            XCTAssertNotNil(scene.bindings.buttonDown[button], "Missing global binding for \(button.protocolName)")
        }
    }

    @MainActor
    func testAdapterDoesNotInstallGenericEncoderFallbacks() {
        let adapter = CompleteControlSurfaceAdapter()
        var scene = MK2SurfaceScene2()

        adapter.installAppEventBindings(into: &scene)

        XCTAssertTrue(scene.bindings.rawEncoder.isEmpty)
        XCTAssertTrue(scene.bindings.encoderTouch.isEmpty)
    }

    func testArrangementPreviewDoesNotExposeAnEditableChannelFocus() {
        let scene = SurfaceScene(
            id: .tracker,
            mode: .song,
            chrome: SurfaceSceneChrome(title: "ARRANGEMENT"),
            content: .song(SurfaceArrangementScene(
                selectedOrderIndex: 0,
                orders: [SurfaceArrangementOrderRow(patternLabel: "Pattern 0", length: 64)],
                previewChannels: [
                    SurfaceChannelSummary(index: 0, label: "CHANNEL 1", value: "", isSelected: true),
                    SurfaceChannelSummary(index: 1, label: "CHANNEL 2", value: "")
                ]
            ))
        )

        let mapped = CompleteControlSurfaceSceneMapper.arrangementScene(from: scene)

        XCTAssertTrue(mapped.preview.channels.allSatisfy { !$0.isFocused })
    }

    @MainActor
    func testAdapterSeparatesPlayAndShiftPlayBindings() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene)
        adapter.installAppEventBindings(into: &scene)

        let play = MK2InputBindings2.ModifiedButton(.play, .unmodified)
        XCTAssertNotNil(scene.bindings.modifiedButtonDown[play])
        XCTAssertEqual(scene.shift?.buttonPolicy, .exclusive)
        XCTAssertNotNil(scene.shift?.bindings.buttonDown[.play])

        scene.bindings.modifiedButtonDown[play]?()
        scene.shift?.bindings.buttonDown[.play]?()
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .button(action: .command(.transportPlay), pressed: true),
            .button(action: .command(.transportRestartPosition), pressed: true),
        ])
    }

    @MainActor
    func testAdapterPublishesTypedWorkflowActions() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene)
        adapter.installAppEventBindings(into: &scene)

        scene.bindings.buttonDown[.scene]?()
        scene.bindings.buttonDown[.fixedVel]?()
        scene.bindings.buttonDown[.keyMode]?()
        scene.bindings.modifiedButtonDown[.init(.padMode, .unmodified)]?()
        scene.shift?.bindings.buttonDown[.padMode]?()
        scene.bindings.buttonDown[.pageRight]?()
        scene.bindings.jog?(.left)
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .button(action: .scene(.scene), pressed: true),
            .button(action: .toggleFixedVelocity, pressed: true),
            .button(action: .command(.toggleAuditionVoiceMode), pressed: true),
            .button(action: .togglePerformancePadLayout, pressed: true),
            .button(action: .togglePerformancePadPolyphony, pressed: true),
            .button(action: .page(.next), pressed: true),
            .button(action: .navigate(.left), pressed: true),
        ])
    }

    @MainActor
    func testAdapterSeparatesClearAndShiftClearPatternBindings() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene)
        adapter.installAppEventBindings(into: &scene)

        let clear = MK2InputBindings2.ModifiedButton(.clear, .unmodified)
        XCTAssertNotNil(scene.bindings.modifiedButtonDown[clear])
        XCTAssertEqual(scene.shift?.buttonPolicy, .exclusive)
        XCTAssertNotNil(scene.shift?.bindings.buttonDown[.clear])

        scene.bindings.modifiedButtonDown[clear]?()
        scene.shift?.bindings.buttonDown[.clear]?()
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .button(action: .command(.clearCell), pressed: true),
            .button(action: .command(.clearCurrentPattern), pressed: true),
        ])
    }

    @MainActor
    func testAdapterMapsInstrumentShortcutColorsAndTwoBindingBanks() async {
        var state = PaulincheAppState()
        state.song.instruments = (0..<16).map { index in
            .wavetable(WavetableInstrument(name: "Instrument \(index + 1)"))
        }
        state.selectedInstrument = 10
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene, deviceModel: nil)

        let firstColor = InstrumentLightGuidePalette.color(forInstrumentIndex: 0).color
        let selectedColor = InstrumentLightGuidePalette.color(forInstrumentIndex: 10).color
        XCTAssertEqual(
            scene.lamps[.instrument1],
            .on(KKRGB(red: firstColor.red, green: firstColor.green, blue: firstColor.blue), intensity: 1)
        )
        XCTAssertEqual(
            scene.shift?.lamps[.instrument3],
            .on(KKRGB(red: selectedColor.red, green: selectedColor.green, blue: selectedColor.blue), intensity: 3)
        )

        adapter.installAppEventBindings(into: &scene)
        scene.bindings.modifiedButtonDown[
            MK2InputBindings2.ModifiedButton(.instrument2, .unmodified)
        ]?()
        scene.shift?.bindings.buttonDown[.instrument3]?()
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .button(action: .selectInstrument(index: 1), pressed: true),
            .button(action: .selectInstrument(index: 10), pressed: true),
        ])
    }

    @MainActor
    func testAdapterDoesNotBindUnavailableInstrumentShortcuts() {
        var state = PaulincheAppState()
        state.song.instruments = [
            .wavetable(WavetableInstrument(name: "Only")),
        ]
        var scene = CompleteControlSurfaceSceneMapper.render(
            ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(state: state)
            ),
            deviceModel: nil
        )

        CompleteControlSurfaceAdapter().installAppEventBindings(into: &scene)

        XCTAssertNotNil(scene.bindings.modifiedButtonDown[
            MK2InputBindings2.ModifiedButton(.instrument1, .unmodified)
        ])
        XCTAssertNil(scene.bindings.modifiedButtonDown[
            MK2InputBindings2.ModifiedButton(.instrument2, .unmodified)
        ])
        XCTAssertNil(scene.shift?.bindings.buttonDown[.instrument1])
    }

    @MainActor
    func testAdapterRoutesUnifiedMIDINotesAndIgnoresUnusedPressure() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene)
        adapter.installAppEventBindings(into: &scene)

        scene.bindings.midi?(KKMIDIEvent(kind: .noteOn, channel: 0, note: 60, velocity: 96))
        scene.bindings.midi?(KKMIDIEvent(polyphonicPressure: 73, note: 60, channel: 0))
        scene.bindings.midi?(KKMIDIEvent(channelPressure: 91, channel: 0))
        scene.bindings.midi?(KKMIDIEvent(kind: .noteOff, channel: 0, note: 60, velocity: 0))
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .noteOn(note: Note(.c, octave: 4), velocity: 96),
            .noteOff(note: Note(.c, octave: 4)),
        ])
    }

    @MainActor
    func testMaschinePadSynthesisUsesTheUnifiedMIDIRoute() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        adapter.configurePerformancePadInputForTesting()
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene, deviceModel: nil)
        adapter.installAppEventBindings(into: &scene)
        let events = [
            KontrolSurfacePadEvent(
                index: 0,
                phase: .down,
                pressure: 0,
                maximumPressure: MaschineMK3Protocol.padMaximumPressure,
                strikeVelocity: 512,
                maximumStrikeVelocity: MaschineMK3Protocol.padMaximumStrikeVelocity,
                timestampNanos: 1
            ),
            KontrolSurfacePadEvent(
                index: 0,
                phase: .pressure,
                pressure: 3072,
                maximumPressure: MaschineMK3Protocol.padMaximumPressure,
                timestampNanos: 2
            ),
            KontrolSurfacePadEvent(
                index: 0,
                phase: .up,
                pressure: 0,
                maximumPressure: MaschineMK3Protocol.padMaximumPressure,
                timestampNanos: 3
            ),
        ]

        for event in events {
            scene.bindings.pad?(event)
        }
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .performancePad(index: 0, phase: .down(velocity: 84)),
            .performancePad(index: 0, phase: .up),
        ])
    }

    @MainActor
    func testAdapterMapsShiftRecordToCountInCommand() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )
        var scene = CompleteControlSurfaceSceneMapper.render(semanticScene)
        adapter.installAppEventBindings(into: &scene)

        XCTAssertNotNil(scene.shift?.bindings.buttonDown[.record])

        scene.shift?.bindings.buttonDown[.record]?()
        await Task.yield()

        XCTAssertEqual(recorder.events, [.button(action: .command(.transportRecordCountIn), pressed: true)])
    }

    func testChannelMeterMapperUsesF1ThroughF4AndVUColours() {
        let frame = ControlSurfaceMeterFrame(
            style: .functionKeys,
            levels: [0, 0.3, 0.8, 1],
            peaks: [0, 0.3, 0.8, 1]
        )
        let lamps = CompleteControlChannelMeterMapper.lamps(for: frame)

        XCTAssertEqual(lamps.keys.sorted(by: { $0.rawValue < $1.rawValue }), [
            .function1, .function2, .function3, .function4
        ])
        XCTAssertEqual(lamps[.function1], .off)
        XCTAssertEqual(lamps[.function2], .on(KKRGB(red: 0x00, green: 0xff, blue: 0x00), intensity: 0x02))
        XCTAssertEqual(lamps[.function3], .on(KKRGB(red: 0xff, green: 0xbf, blue: 0x00), intensity: 0x03))
        XCTAssertEqual(lamps[.function4], .on(KKRGB(red: 0xff, green: 0x00, blue: 0x00), intensity: 0x03))
    }

    func testHardwareMetersConsumeTheSameTaperedBinsAsTheAppMeter() {
        let segmentCount = 12
        let appBin = AudioMeterScale.segmentBin(forAmplitude: 0.01, segmentCount: segmentCount)
        let projectedLevel = Double(appBin) / Double(segmentCount)

        let functionLamps = CompleteControlChannelMeterMapper.lamps(for: ControlSurfaceMeterFrame(
            style: .functionKeys,
            levels: [projectedLevel, 0, 0, 0],
            peaks: [projectedLevel, 0, 0, 0]
        ))
        XCTAssertEqual(appBin, 2)
        XCTAssertEqual(
            functionLamps[.function1],
            .on(KKRGB(red: 0x00, green: 0xff, blue: 0x00), intensity: 0x01)
        )

        let auroraLamps = CompleteControlChannelMeterMapper.lamps(for: ControlSurfaceMeterFrame(
            style: .auroraStrip,
            levels: [projectedLevel, 0, 0, 0],
            peaks: [0, 0, 0, 0]
        ))
        guard case let .on(_, firstIntensity)? = auroraLamps[.strip1] else {
            return XCTFail("Expected the tapered dBFS Aurora zone to illuminate its first segment")
        }
        XCTAssertEqual(firstIntensity, 0x03)
        XCTAssertEqual(auroraLamps[.strip2], .off)
        XCTAssertEqual(auroraLamps[.strip3], .off)
    }

    func testAuroraMeterUsesFourSeparatedRainbowZones() {
        let frame = ControlSurfaceMeterFrame(
            style: .auroraStrip,
            levels: [1, 0.5, 0.25, 0],
            peaks: [0, 0, 0, 0],
            phase: 0.4
        )
        let lamps = CompleteControlChannelMeterMapper.lamps(for: frame)

        let stripLEDs = (KKMK2ButtonLED.strip1.rawValue...KKMK2ButtonLED.strip25.rawValue)
            .compactMap(KKMK2ButtonLED.init(rawValue:))
        XCTAssertEqual(Set(lamps.keys), Set(stripLEDs))
        XCTAssertEqual(lamps[.strip7], .off)
        XCTAssertEqual(lamps[.strip13], .off)
        XCTAssertEqual(lamps[.strip19], .off)

        guard case let .on(channel1Color, channel1Intensity)? = lamps[.strip1],
              case let .on(channel2Color, _)? = lamps[.strip8],
              case let .on(channel3Color, _)? = lamps[.strip14] else {
            return XCTFail("Expected illuminated Aurora channel zones")
        }
        XCTAssertEqual(channel1Intensity, 0x03)
        XCTAssertEqual(lamps[.strip20], .off)
        XCTAssertNotEqual(channel1Color, channel2Color)
        XCTAssertNotEqual(channel2Color, channel3Color)
    }

    func testAuroraMeterUsesFractionalEdgeBrightnessAndDarkInactiveSegments() {
        let frame = ControlSurfaceMeterFrame(
            style: .auroraStrip,
            levels: [0.25, 0, 0, 0],
            peaks: [0, 0, 0, 0]
        )
        let lamps = CompleteControlChannelMeterMapper.lamps(for: frame)

        guard case let .on(_, firstIntensity)? = lamps[.strip1],
              case let .on(_, edgeIntensity)? = lamps[.strip2] else {
            return XCTFail("Expected a full segment and a fractional edge")
        }
        XCTAssertEqual(firstIntensity, 0x03)
        XCTAssertEqual(edgeIntensity, 0x02)
        XCTAssertEqual(lamps[.strip3], .off)
        XCTAssertEqual(lamps[.strip8], .off)
    }

    func testAuroraMeterShowsPeakStarAndTouchMarker() {
        let frame = ControlSurfaceMeterFrame(
            style: .auroraStrip,
            levels: [0, 0, 0, 0],
            peaks: [0.5, 0, 0, 0]
        )
        let lamps = CompleteControlChannelMeterMapper.lamps(for: frame, stripTouchPosition: 1)

        XCTAssertEqual(lamps[.strip3], .white)
        XCTAssertEqual(lamps[.strip25], .white)
    }

    func testPatternSceneMapsToMK2SurfaceScene() {
        var state = PaulincheAppState()
        state.song.title = "Adapter Test"
        state.cursor.row = 7
        state.cursor.channel = 1
        state.playback.mutedChannels = [1]
        state.playback.soloedChannels = [2]
        state.song.patterns[0].rows[7].cells[1] = PatternCell(
            note: Note(.c, octave: 4),
            instrument: 0,
            volume: 32,
            effect: EffectCommand(code: "F", argument: 0x06)
        )
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        let fixture = CompleteControlSurfaceSceneMapper.patternScene(from: scene)
        let rendered = CompleteControlSurfaceSceneMapper.render(scene)

        XCTAssertEqual(fixture.channels[1].isMuted, true)
        XCTAssertEqual(fixture.channels[2].isSoloed, true)
        XCTAssertEqual(fixture.channels[1].label, "CHANNEL 2")
        XCTAssertEqual(fixture.rowInfo.map(\.kind), [.instrument, .volume, .effect])
        XCTAssertEqual(fixture.rowInfo[1].value, "32 / 64")
        XCTAssertEqual(fixture.rowInfo[2].value, "F06  Set speed")
        XCTAssertNotNil(rendered.displays[0])
        XCTAssertNotNil(rendered.displays[1])
    }

    func testKeyColorsMapMIDINotesOntoThePhysicalKeybed() {
        var state = PaulincheAppState()
        // Root note above the old 25-key window: C-5 upwards used to go dark.
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.a, octave: 5), instrument: 0)
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))
        let midiNote = Note(.a, octave: 5).midiNote
        XCTAssertNotNil(scene.chrome.keyColors[midiNote])

        let s61 = CompleteControlSurfaceSceneMapper.render(scene, deviceModel: .s61MK2)
        XCTAssertNotNil(s61.keyColors[midiNote - 36])

        let s88 = CompleteControlSurfaceSceneMapper.render(scene, deviceModel: .s88MK2)
        XCTAssertNotNil(s88.keyColors[midiNote - 21])

        let maschine = CompleteControlSurfaceSceneMapper.render(scene, deviceModel: nil)
        XCTAssertTrue(maschine.keyColors.isEmpty)
    }

    func testMaschineKeyboardHoldBuildsRootOctavePickerAndReportsSelection() {
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                uiState: SurfaceUIState(noteInputOctave: 5)
            )
        )
        let recorder = OctaveSelectionRecorder()
        let maschine = CompleteControlSurfaceSceneMapper.render(
            semanticScene,
            deviceModel: nil,
            onNoteInputOctave: { recorder.octaves.append($0) }
        )

        guard let layer = maschine.heldButtonLayers.first(where: { $0.trigger == .keyboard }) else {
            return XCTFail("Expected the MASCHINE KEYBOARD hold layer")
        }
        XCTAssertNotNil(layer.displays[0])
        XCTAssertNotNil(layer.displays[1])
        XCTAssertEqual(layer.lamps[.function6], .white)
        XCTAssertNotEqual(layer.lamps[.function1], .off)

        layer.bindings.buttonDown[.function1]?()
        XCTAssertEqual(recorder.octaves, [0])

        let kontrol = CompleteControlSurfaceSceneMapper.render(
            semanticScene,
            deviceModel: .s61MK2
        )
        XCTAssertFalse(kontrol.heldButtonLayers.contains { $0.trigger == .keyboard })
    }

    func testPatternHoldCommandBarIsSharedByKontrolAndMaschineAndPreservesContext() throws {
        var state = PaulincheAppState()
        state.song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4))
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: state)
        )
        let recorder = CommandSelectionRecorder()
        let kontrol = CompleteControlSurfaceSceneMapper.render(
            semanticScene,
            deviceModel: .s61MK2,
            onCommandSoftKey: { index, action in
                recorder.indices.append(index)
                recorder.actions.append(action)
            }
        )

        guard let layer = kontrol.heldButtonLayers.first(where: { $0.trigger == .pattern }) else {
            return XCTFail("Expected the PATTERN command layer")
        }
        let layerLeft = try XCTUnwrap(layer.displays[0])
        let layerRight = try XCTUnwrap(layer.displays[1])
        let baseLeft = try XCTUnwrap(kontrol.displays[0])
        let baseRight = try XCTUnwrap(kontrol.displays[1])
        XCTAssertEqual(layerLeft[100, 200], (baseLeft[100, 200] >> 1) & 0x7BEF)
        XCTAssertEqual(layerRight[300, 200], (baseRight[300, 200] >> 1) & 0x7BEF)
        XCTAssertNotEqual(layerLeft[10, 10], baseLeft[10, 10])

        layer.bindings.buttonDown[.function5]?()
        XCTAssertEqual(recorder.indices, [4])
        XCTAssertEqual(recorder.actions, [
            SurfaceCommandAction(commandID: .rotateCurrentPatternRows, payload: .integer(-1))
        ])
        if let directory = ProcessInfo.processInfo.environment["PAULINCHE_SNAPSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try PixelSnapshot.write(
                layer.displays.compactMap { $0 },
                to: "\(directory)/paulinche-pattern-command-bar.png"
            )
        }

        let maschine = CompleteControlSurfaceSceneMapper.render(semanticScene, deviceModel: nil)
        XCTAssertTrue(maschine.heldButtonLayers.contains { $0.trigger == .pattern })
        XCTAssertTrue(maschine.heldButtonLayers.contains { $0.trigger == .keyboard })
    }

    func testArrangementUsesSceneHoldLayerAndLeavesBaseFunctionKeysFree() throws {
        var state = PaulincheAppState()
        _ = Arranger.appendEmptyPattern(afterOrder: 0, in: &state.song)
        let semanticScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(mode: .song)
            )
        )
        let recorder = CommandSelectionRecorder()
        let rendered = CompleteControlSurfaceSceneMapper.render(
            semanticScene,
            deviceModel: .s61MK2,
            onCommandSoftKey: { index, action in
                recorder.indices.append(index)
                recorder.actions.append(action)
            }
        )

        XCTAssertNil(rendered.bindings.buttonDown[.function1])
        guard let layer = rendered.heldButtonLayers.first(where: { $0.trigger == .scene }) else {
            return XCTFail("Expected the SCENE command layer")
        }
        XCTAssertEqual(layer.lamps[.function7], .off)
        layer.bindings.buttonDown[.function1]?()
        layer.bindings.buttonDown[.function7]?()
        layer.bindings.buttonDown[.function8]?()

        XCTAssertEqual(recorder.indices, [0, 7])
        XCTAssertEqual(recorder.actions, [
            SurfaceCommandAction(commandID: .appendPattern),
            SurfaceCommandAction(commandID: .deleteCurrentOrder),
        ])
        if let directory = ProcessInfo.processInfo.environment["PAULINCHE_SNAPSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try PixelSnapshot.write(
                layer.displays.compactMap { $0 },
                to: "\(directory)/paulinche-arrangement-command-bar.png"
            )
        }
    }

    @MainActor
    func testMaschinePadEventsPreservePhysicalIdentity() async {
        let recorder = TransportEventRecorder()
        let adapter = CompleteControlSurfaceAdapter { event in
            recorder.events.append(event)
        }
        adapter.configurePerformancePadInputForTesting()
        var scene = CompleteControlSurfaceSceneMapper.render(
            ControlSurfaceProjector.surfaceScene(
                for: ControlSurfaceProjectionContext(state: PaulincheAppState())
            ),
            deviceModel: nil
        )
        adapter.installAppEventBindings(into: &scene)

        let down = KontrolSurfacePadEvent(
            index: 0,
            phase: .down,
            pressure: 0,
            maximumPressure: MaschineMK3Protocol.padMaximumPressure,
            strikeVelocity: 512,
            maximumStrikeVelocity: MaschineMK3Protocol.padMaximumStrikeVelocity,
            timestampNanos: 1
        )
        let up = KontrolSurfacePadEvent(
            index: 0,
            phase: .up,
            pressure: 0,
            maximumPressure: MaschineMK3Protocol.padMaximumPressure,
            timestampNanos: 2
        )
        scene.bindings.pad?(down)
        scene.bindings.pad?(up)
        await Task.yield()

        XCTAssertEqual(recorder.events, [
            .performancePad(index: 0, phase: .down(velocity: 84)),
            .performancePad(index: 0, phase: .up),
        ])
    }

    func testShiftLampsOpenALampOnlyShiftLayer() {
        let state = PaulincheAppState()
        let context = ControlSurfaceProjectionContext(
            state: state,
            uiState: SurfaceUIState(canUndo: true, canRedo: false)
        )
        let scene = ControlSurfaceProjector.surfaceScene(for: context)
        XCTAssertEqual(scene.chrome.lamps[.undo], .dim)
        XCTAssertEqual(scene.chrome.shiftLamps[.undo], .off)
        // SHIFT+REC is the momentary record count-in (dim = pressable).
        XCTAssertEqual(scene.chrome.shiftLamps[.record], .dim)
        XCTAssertEqual(scene.chrome.shiftLamps[.play], .dim)

        let countInScene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: state,
                uiState: SurfaceUIState(canUndo: true, canRedo: false, isCountingIn: true)
            )
        )
        XCTAssertEqual(countInScene.chrome.shiftLamps[.record], .blink)

        let rendered = CompleteControlSurfaceSceneMapper.render(scene)

        // The tracker scene has no shift display content: the layer exists
        // purely for its lamps and keeps the base frames visible.
        guard let shift = rendered.shift else {
            return XCTFail("Expected a lamp-only shift layer")
        }
        XCTAssertEqual(shift.buttonPolicy, .exclusive)
        XCTAssertEqual(shift.displays.compactMap { $0 }.count, 0)
        XCTAssertNotEqual(rendered.lamps[.undoRedo], .off)
        XCTAssertEqual(shift.lamps[.undoRedo], .off)

        // With redo available, the shifted lamp advertises it.
        let redoContext = ControlSurfaceProjectionContext(
            state: state,
            uiState: SurfaceUIState(canUndo: true, canRedo: true)
        )
        let redoRendered = CompleteControlSurfaceSceneMapper.render(
            ControlSurfaceProjector.surfaceScene(for: redoContext)
        )
        XCTAssertNotEqual(redoRendered.shift?.lamps[.undoRedo], .off)
    }

    @MainActor
    func testPatternExclusiveLayerBindsOnlyAdvertisedAlternates() {
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            uiState: SurfaceUIState(canUndo: true, canRedo: true)
        )
        let semanticScene = ControlSurfaceProjector.surfaceScene(for: context)
        var rendered = CompleteControlSurfaceSceneMapper.render(semanticScene)
        let adapter = CompleteControlSurfaceAdapter()

        adapter.installAppEventBindings(into: &rendered)

        XCTAssertEqual(rendered.shift?.buttonPolicy, .exclusive)
        XCTAssertNotEqual(rendered.lamps[.keyMode], .off)
        XCTAssertNotNil(rendered.bindings.buttonDown[.keyMode])
        XCTAssertNotNil(rendered.shift?.bindings.buttonDown[.play])
        XCTAssertNotNil(rendered.shift?.bindings.buttonDown[.record])
        XCTAssertNotNil(rendered.shift?.bindings.buttonDown[.undoRedo])
        XCTAssertNil(rendered.shift?.bindings.buttonDown[.stop])
        XCTAssertNil(rendered.shift?.bindings.buttonDown[.loop])
        XCTAssertNil(rendered.shift?.lamps[.stop])
        XCTAssertNil(rendered.shift?.lamps[.loop])

        let unavailableContext = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            uiState: SurfaceUIState(canUndo: true, canRedo: false)
        )
        var unavailable = CompleteControlSurfaceSceneMapper.render(
            ControlSurfaceProjector.surfaceScene(for: unavailableContext)
        )
        adapter.installAppEventBindings(into: &unavailable)
        XCTAssertEqual(unavailable.shift?.lamps[.undoRedo], .off)
        XCTAssertNil(unavailable.shift?.bindings.buttonDown[.undoRedo])
    }

    func testPatternFixtureCarriesProjectedRowsAndSoftKeySlots() {
        var state = PaulincheAppState()
        state.cursor.row = 3
        state.song.patterns[0].rows[3].cells[0] = PatternCell(
            note: Note(.d, octave: 4),
            instrument: 1,
            effect: EffectCommand(code: "F", argument: 0x06)
        )
        let scene = ControlSurfaceProjector.surfaceScene(for: ControlSurfaceProjectionContext(state: state))

        let fixture = CompleteControlSurfaceSceneMapper.patternScene(from: scene)

        XCTAssertEqual(fixture.selectedRowIndex, 3)
        XCTAssertEqual(fixture.rows.first?.index, 0)
        XCTAssertTrue(fixture.rows.contains { row in
            row.cells.contains(MK2PaulinchePatternCell(note: "D-4", instrument: "02", effect: "F06"))
        })
        XCTAssertEqual(fixture.softKeys[4].commandID, PaulincheCommandID.transposeFocusedNotes.rawValue)
        XCTAssertEqual(fixture.softKeys[4].integerPayload, 12)
    }

    func testInstrumentSceneMapsToMK2SurfaceScene() {
        let sample = SampleInstrument(
            name: "Snare",
            color: .magenta,
            metadata: SampleMetadata(frameCount: 64, sampleRate: 44_100, channelCount: 1),
            frames: (0..<64).map { Float(sin(Double($0) * 0.2)) },
            outputLevel: 0.5,
            startOffsetFrame: 4,
            endFrame: 60,
            loop: SampleLoop(startFrame: 16, endFrame: 48)
        )
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 1,
                instrument: .sample(sample),
                playheadProgress: 0.25,
                canTrim: true
            )
        )
        let scene = ControlSurfaceProjector.surfaceScene(for: context)

        let fixture = CompleteControlSurfaceSceneMapper.instrumentScene(from: scene)
        let rendered = CompleteControlSurfaceSceneMapper.render(scene)

        XCTAssertEqual(fixture.instrumentIndex, 1)
        XCTAssertEqual(fixture.kind, .sample)
        XCTAssertEqual(fixture.instrumentColorGradient, MK2PaulincheInstrumentColorGradient(
            top: KKRGB(red: 255, green: 82, blue: 255),
            center: KKRGB(red: 255, green: 0, blue: 255),
            bottom: KKRGB(red: 184, green: 0, blue: 184)
        ))
        XCTAssertEqual(fixture.playheadProgress, 0.25)
        XCTAssertEqual(fixture.parameters.map(\.label), ["LOOP ST", "LOOP END", "START", "END", "LEVEL", "FINE", "ROOT", ""])
        XCTAssertEqual(fixture.waveform.maxima.count, 64)
        XCTAssertEqual(fixture.loopRegion?.lowerBound ?? 0, 0.25, accuracy: 0.01)
        XCTAssertEqual(fixture.loopRegion?.upperBound ?? 0, 0.75, accuracy: 0.01)
        XCTAssertEqual(fixture.softKeys[4].label, "NORM")
        XCTAssertEqual(fixture.softKeys[5].label, "REV")
        XCTAssertEqual(fixture.softKeys[6].label, "FADE")
        XCTAssertEqual(fixture.softKeys[7].label, "TRIM")
        XCTAssertNotNil(rendered.displays[0])
        XCTAssertNotNil(rendered.displays[1])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function5])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function6])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function7])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function8])
    }

    func testInputCaptureOverlayChangesBothDisplaysWithoutReplacingBindings() {
        let sample = SampleInstrument(
            name: "Snare",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 44_100, channelCount: 1),
            frames: Array(repeating: 0, count: 64)
        )
        let baseContext = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 0,
                instrument: .sample(sample)
            )
        )
        let baseScene = ControlSurfaceProjector.surfaceScene(for: baseContext)
        let baseRendered = CompleteControlSurfaceSceneMapper.render(baseScene)

        var captureContext = baseContext
        captureContext.instrumentEditor?.inputCaptureOverlay = SurfaceInputCaptureOverlay(
            title: "MIDI Input",
            prompt: "Play a key to set the tuning root."
        )
        let captureScene = ControlSurfaceProjector.surfaceScene(for: captureContext)
        let captureRendered = CompleteControlSurfaceSceneMapper.render(captureScene)

        XCTAssertNotEqual(captureRendered.displays[0], baseRendered.displays[0])
        XCTAssertNotEqual(captureRendered.displays[1], baseRendered.displays[1])
        XCTAssertNotNil(captureRendered.bindings.buttonDown[.function5])
    }

    func testWavetableInstrumentSceneMapsPagesFunctionKeysAndEnabledEncoders() {
        var wavetable = WavetableInstrument(name: "Pulse Lab", waveform: .pulse, frameCount: 8)
        wavetable.synthProgram.vibrato.isEnabled = true
        wavetable.synthProgram.vibrato.beatSyncPeriod = 0.5
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    wavetablePage: .vibrato
                )
            )
        )

        let fixture = CompleteControlSurfaceSceneMapper.instrumentScene(from: scene)
        let rendered = CompleteControlSurfaceSceneMapper.render(scene)

        XCTAssertEqual(fixture.kind, .wavetable)
        XCTAssertEqual(fixture.wavetablePage, .vibrato)
        XCTAssertEqual(fixture.parameters[0].label, "SHAPE")
        XCTAssertFalse(fixture.parameters[1].isEnabled)
        XCTAssertEqual(fixture.softKeys[0].label, "VIBRATO")
        XCTAssertTrue(fixture.softKeys[0].isSelected)
        XCTAssertNotNil(rendered.bindings.buttonDown[.function1])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function2])
        XCTAssertNotNil(rendered.bindings.buttonDown[.function3])
        XCTAssertNil(rendered.bindings.rawEncoder[2])
        XCTAssertNotNil(rendered.bindings.rawEncoder[1])
        XCTAssertNotNil(rendered.bindings.rawEncoder[6])
    }

    func testHybridAttackPageMapsToKitAndUsesAttackWaveform() {
        var wavetable = WavetableInstrument(name: "Hybrid", waveform: .pulse, frameCount: 8)
        wavetable.attack = WavetableAttack(
            name: "Pick",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 8_000, channelCount: 1),
            frames: (0..<64).map { Float(sin(Double($0) * 0.2)) },
            startOffsetFrame: 8,
            endFrame: 56,
            crossfadeCycles: 2
        )
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(
                state: PaulincheAppState(),
                instrumentEditor: ControlSurfaceInstrumentEditorContext(
                    instrumentIndex: 0,
                    instrument: .wavetable(wavetable),
                    attackPlayheadProgress: 0.4,
                    wavetablePage: .attack
                )
            )
        )

        let fixture = CompleteControlSurfaceSceneMapper.instrumentScene(from: scene)

        XCTAssertEqual(fixture.wavetablePage, .attack)
        XCTAssertEqual(fixture.parameters.map(\.label), ["SAMPLE", "LEVEL", "ROOT", "FINE", "START", "END", "HANDOFF", ""])
        XCTAssertTrue(fixture.waveform.maxima.isEmpty)
        XCTAssertFalse(fixture.hybridTimeline?.attackWaveform.isEmpty ?? true)
        XCTAssertFalse(fixture.hybridTimeline?.bodyWaveform.isEmpty ?? true)
        XCTAssertEqual(fixture.hybridTimeline?.bodyFrameCount, 8)
        XCTAssertEqual(fixture.hybridTimeline?.attackStartFraction ?? 0, 0.125, accuracy: 0.0001)
        XCTAssertEqual(fixture.hybridTimeline?.attackEndFraction ?? 0, 0.875, accuracy: 0.0001)
        XCTAssertEqual(fixture.hybridTimeline?.playheadSegment, .attack)
        XCTAssertEqual(fixture.hybridTimeline?.playheadProgress, 0.4)
        XCTAssertEqual(fixture.softKeys[0].label, "PREV")
        XCTAssertEqual(fixture.softKeys[1].label, "NEXT")
        XCTAssertEqual(fixture.softKeys[2].label, "REMOVE")
    }

    func testInstrumentSceneShiftSoftKeysBuildTheShiftLayer() {
        let sample = SampleInstrument(
            name: "Snare",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 44_100, channelCount: 1),
            frames: (0..<64).map { Float(sin(Double($0) * 0.2)) },
            outputLevel: 0.5,
            loop: SampleLoop(startFrame: 16, endFrame: 48)
        )
        let context = ControlSurfaceProjectionContext(
            state: PaulincheAppState(),
            instrumentEditor: ControlSurfaceInstrumentEditorContext(
                instrumentIndex: 0,
                instrument: .sample(sample),
                playheadProgress: nil,
                canTrim: false
            )
        )
        let scene = ControlSurfaceProjector.surfaceScene(for: context)

        let fixture = CompleteControlSurfaceSceneMapper.instrumentScene(from: scene)
        XCTAssertEqual(fixture.shiftSoftKeys[5].label, "BAKE REV")
        XCTAssertEqual(fixture.shiftSoftKeys[6].label, "XFADE LP")
        XCTAssertTrue(fixture.shiftSoftKeys[5].isEnabled)

        let recorder = ShiftPressRecorder()
        let rendered = CompleteControlSurfaceSceneMapper.render(
            scene,
            onShiftSoftKey: { index, _ in recorder.indices.append(index) }
        )

        XCTAssertNotNil(rendered.shift)
        XCTAssertNil(rendered.shift?.displays[0])
        XCTAssertNotNil(rendered.shift?.displays[1])

        rendered.shift?.bindings.buttonDown[.function6]?()
        rendered.shift?.bindings.buttonDown[.function7]?()
        // F5/F8 carry no shift action: the layer binds a swallow, never the base action.
        rendered.shift?.bindings.buttonDown[.function5]?()
        rendered.shift?.bindings.buttonDown[.function8]?()
        XCTAssertEqual(recorder.indices, [5, 6])
        XCTAssertNotNil(rendered.shift?.bindings.buttonDown[.function5])
        XCTAssertNotNil(rendered.shift?.bindings.buttonDown[.function8])
    }

    func testSceneWithoutShiftSoftKeysDeclaresNoShiftDisplays() {
        let scene = ControlSurfaceProjector.surfaceScene(
            for: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )

        let rendered = CompleteControlSurfaceSceneMapper.render(scene)

        // Every Paulinche scene declares the exclusive button layer, while nil
        // display frames deliberately keep the base OLED content visible.
        XCTAssertEqual(rendered.shift?.displays.compactMap { $0 }.count, 0)
        XCTAssertEqual(rendered.shift?.bindings.buttonDown.isEmpty, true)
        XCTAssertEqual(rendered.shift?.buttonPolicy, .exclusive)
    }
}
