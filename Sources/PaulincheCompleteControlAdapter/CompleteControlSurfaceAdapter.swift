import CornucopiaCore
import Foundation
import KompleteKontrol
import KontrolSurfaceKit2
import PaulincheControl
import PaulincheCore
import PaulincheSurfaceKit

private let logger = Cornucopia.Core.Logger(subsystem: "Paulinche", category: "CompleteControlAdapter")

public final class CompleteControlSurfaceAdapter: PaulincheControlSurfacePort, @unchecked Sendable {
    public typealias EventSink = @MainActor @Sendable (_ event: ControlSurfaceEvent) -> Void

    private let surface: MK2Surface2
    private let renderer: FreeTypeTextRenderer?
    private let identityCredits: ControlSurfaceIdentityCredits?
    private let eventSink: EventSink
    private let stateLock = NSLock()
    private var storedConnectionState: ControlSurfaceConnectionState = .stopped
    /// The connected keybed, cached from the surface once a session is up. Nil
    /// is meaningful: pad controllers have note input but no key light guide.
    /// S61 is retained only as the legacy-daemon fallback until identity arrives.
    private var storedDeviceModel: KompleteKontrolDeviceModel? = .s61MK2
    private var storedDeviceCapabilities = ControlSurfaceDeviceInfo.legacyKompleteKontrol.capabilities
    /// Mirrors Kit2's calibrated strike state while preserving physical pad
    /// identity for Paulinche's typed performance-pad events.
    private var performancePadSynthesizer = KontrolPadMIDISynthesizer()
    private var storedMeterFrame: ControlSurfaceMeterFrame?
    private var storedLightGuideFrame: ControlSurfaceLightGuideFrame?
    private var instrumentActivityGeneration: UInt64 = 0
    private var storedAvailableSceneButtons: Set<ControlSurfaceSceneButton> = [.scene, .pattern, .setup]
    /// Not-yet-delivered rotation, summed per encoder under `stateLock` so a
    /// congested main actor never accumulates a queue of stale steps.
    private var pendingEncoderDeltas: [Int: Int] = [:]
    private var encoderDeliveryScheduled = false
    private var storedStripTouchPosition: Double?
    private var stripTouchGeneration: UInt64 = 0
    private let connectionStream: AsyncStream<ControlSurfaceConnectionState>
    private let connectionContinuation: AsyncStream<ControlSurfaceConnectionState>.Continuation
    private var connectionTask: Task<Void, Never>?

    public init(
        surface: MK2Surface2? = nil,
        daemonSocketPath: String? = nil,
        renderer: FreeTypeTextRenderer? = try? FreeTypeTextRenderer(),
        identityCredits: ControlSurfaceIdentityCredits? = nil,
        eventSink: @escaping EventSink = { _ in }
    ) {
        // Route Kit2's blown-feel-budget diagnostic into the app's unified
        // logging instead of its bare-stderr fallback. An explicit daemon
        // socket pins this adapter to one product-bound daemon so two adapters
        // in the composite port cannot race for the same endpoint.
        self.surface = surface ?? MK2Surface2(options: .init(
            tickHz: 60,
            inputDelaySink: { logger.notice("\($0)") },
            daemonSocketPath: daemonSocketPath
        ))
        self.renderer = renderer
        self.identityCredits = identityCredits
        self.eventSink = eventSink
        var continuation: AsyncStream<ControlSurfaceConnectionState>.Continuation!
        self.connectionStream = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { continuation = $0 }
        self.connectionContinuation = continuation
    }

    deinit {
        connectionTask?.cancel()
        connectionContinuation.finish()
    }

    public var connectionState: ControlSurfaceConnectionState {
        stateLock.lock()
        defer { stateLock.unlock() }
        return storedConnectionState
    }

    public var connectionStates: AsyncStream<ControlSurfaceConnectionState> {
        connectionStream
    }

    public func start() {
        publish(.connecting)
        connectionTask?.cancel()
        connectionTask = Task { [weak self, surface] in
            for await state in await surface.connectionStates {
                guard let self else { return }
                if case .connected = state {
                    let nativeDeviceInfo = await surface.deviceInfo
                    let profile = await surface.deviceProfile
                    let nativeDeviceModel = await surface.deviceModel
                    let device = Self.controlSurfaceDeviceInfo(
                        nativeDeviceInfo: nativeDeviceInfo,
                        profile: profile
                    )
                    let projectionModel = device.capabilities.hasLightGuide
                        ? nativeDeviceModel ?? .s61MK2
                        : nil
                    self.storeDeviceProjection(
                        model: projectionModel,
                        capabilities: device.capabilities
                    )
                    self.publish(Self.connectionState(from: state, device: device))
                } else {
                    self.publish(Self.connectionState(from: state))
                }
            }
        }
        Task { [surface] in
            await surface.start()
        }
    }

    public func stop() {
        connectionTask?.cancel()
        connectionTask = nil
        Task { [surface] in
            await surface.stop()
        }
        publish(.stopped)
    }

    /// Presents the splash/about pair immediately — typically before the first real
    /// projection is attached, so the displays greet instead of staying dark while
    /// the app warms up. Transport and navigation bindings are installed so the
    /// hardware is already live.
    public func showSplash(artwork: Data? = nil) {
        presentImage(artwork: artwork)
    }

    /// The ABOUT scene (SETUP on the hardware) shows the same identity artwork as
    /// the splash, but persistently — the app re-presents it each refresh until
    /// the user leaves via SETUP/PATTERN/SCENE.
    public func showAbout(artwork: Data?) {
        presentImage(artwork: artwork, activeSceneButton: .setup)
    }

    public func presentConfirmation(
        _ confirmation: ControlSurfaceConfirmation,
        completion: @escaping @MainActor @Sendable (ControlSurfaceConfirmationResult) -> Void
    ) {
        let scene = Self.confirmationScene(confirmation, completion: completion)
        Task { [surface] in
            await surface.present(scene)
        }
    }

    static func confirmationScene(
        _ confirmation: ControlSurfaceConfirmation,
        completion: @escaping @MainActor @Sendable (ControlSurfaceConfirmationResult) -> Void
    ) -> MK2SurfaceScene2 {
        MK2ModalDialog(
            severity: .warning,
            title: confirmation.title,
            message: confirmation.message,
            actions: [
                MK2ModalDialogAction(
                    confirmation.confirmTitle,
                    detail: confirmation.confirmDetail
                ),
            ],
            onSelectionChange: { _ in },
            onConfirm: { _ in
                Task { @MainActor in
                    completion(.confirmed)
                }
            },
            onDismiss: {
                Task { @MainActor in
                    completion(.dismissed)
                }
            }
        ).scene()
    }

    private func presentImage(artwork: Data?, activeSceneButton: ControlSurfaceSceneButton? = nil) {
        // The artwork spans both displays (960×272); decode it at that size so it
        // maps pixel-for-pixel — a single-screen decode would squash it.
        let image = artwork.flatMap {
            MK2PixelImage(data: $0, width: MK2PixelFrame.width * 2, height: MK2PixelFrame.height)
        }
        let credits = identityCredits.map {
            MK2PaulincheSplashCredits(
                copyrightLine: $0.copyrightLine,
                versionLine: $0.versionLine
            )
        }
        var rendered = MK2PaulincheSplashRenderer.surfaceScene(
            artwork: image,
            credits: credits,
            renderer: renderer
        )
        if let activeSceneButton {
            stateLock.lock()
            let available = storedAvailableSceneButtons.union([activeSceneButton])
            stateLock.unlock()
            rendered.lamps.merge(CompleteControlSurfaceSceneMapper.sceneButtonLamps(
                SurfaceSceneNavigation(active: activeSceneButton, available: available)
            )) { _, centralized in centralized }
        }
        installAppEventBindings(into: &rendered)
        Task { [surface] in
            await surface.present(rendered)
        }
    }

    public func render(_ scene: SurfaceScene) {
        stateLock.lock()
        storedAvailableSceneButtons = scene.navigation.available
        let isOffline: Bool = switch storedConnectionState {
            case .hardwareOffline, .retrying:
                true
            case .stopped, .connecting, .connected:
                false
        }
        stateLock.unlock()
        guard !isOffline else { return }
        var rendered = CompleteControlSurfaceSceneMapper.render(
            scene,
            renderer: renderer,
            deviceModel: deviceModel,
            onSoftKey: { [weak self] index, _ in
                Task { @MainActor [weak self] in
                    self?.eventSink(.button(action: .softKey(index: index, layer: .base), pressed: true))
                }
            },
            // The surface resolved the held-SHIFT layer already; the app sees a
            // plain distinct button, never modifier state.
            onShiftSoftKey: { [weak self] index, _ in
                Task { @MainActor [weak self] in
                    self?.eventSink(.button(action: .softKey(index: index, layer: .shift), pressed: true))
                }
            },
            onCommandSoftKey: { [weak self] index, _ in
                Task { @MainActor [weak self] in
                    self?.eventSink(.button(action: .softKey(index: index, layer: .command), pressed: true))
                }
            },
            onNoteInputOctave: { [weak self] octave in
                self?.send(.button(action: .setNoteInputOctave(octave), pressed: true))
            },
            onEncoderTouch: { [weak self] index, touching in
                self?.send(.encoderTouch(index: index, touching: touching))
            },
            onEncoderChange: { [weak self] index, delta in
                self?.send(.encoder(index: index, delta: delta))
            },
            onEncoderDoubleTouch: { [weak self] index in
                self?.send(.encoderDoubleTouch(index: index))
            }
        )
        installAppEventBindings(into: &rendered)
        Task { [surface] in
            await surface.present(rendered)
        }
    }

    public func render(_ frame: ControlSurfaceFrame) {
        _ = frame
    }

    public func renderPlaybackMeters(_ frame: ControlSurfaceMeterFrame?) {
        stateLock.lock()
        storedMeterFrame = frame
        if frame?.style != .auroraStrip {
            storedStripTouchPosition = nil
            stripTouchGeneration &+= 1
        }
        let touchPosition = storedStripTouchPosition
        let lightGuideFrame = storedLightGuideFrame
        let isOffline: Bool = switch storedConnectionState {
            case .hardwareOffline, .retrying:
                true
            case .stopped, .connecting, .connected:
                false
        }
        stateLock.unlock()
        guard !isOffline else { return }
        presentRealtimeLampOverlay(
            meterFrame: frame,
            lightGuideFrame: lightGuideFrame,
            touchPosition: touchPosition
        )
    }

    public func renderPlaybackLightGuide(_ frame: ControlSurfaceLightGuideFrame?) {
        stateLock.lock()
        storedLightGuideFrame = frame
        instrumentActivityGeneration &+= 1
        let activityGeneration = instrumentActivityGeneration
        let meterFrame = storedMeterFrame
        let touchPosition = storedStripTouchPosition
        let isOffline: Bool = switch storedConnectionState {
            case .hardwareOffline, .retrying:
                true
            case .stopped, .connecting, .connected:
                false
        }
        stateLock.unlock()
        guard !isOffline else { return }
        let keys = frame.map { Self.lightGuideKeys(from: $0, deviceModel: deviceModel) }
        let pads = frame.map(Self.performancePadLights(from:))
        Task { [surface] in
            await surface.presentKeyOverlay(keys)
            await surface.presentPadOverlay(pads)
        }
        presentRealtimeLampOverlay(
            meterFrame: meterFrame,
            lightGuideFrame: frame,
            touchPosition: touchPosition
        )
        if frame?.activeInstrumentColors.isEmpty == false {
            scheduleInstrumentActivityClear(generation: activityGeneration)
        }
    }

    static func lightGuideKeys(
        from frame: ControlSurfaceLightGuideFrame,
        deviceModel: KompleteKontrolDeviceModel?
    ) -> [Int: MK2LightGuideColor] {
        guard let deviceModel else { return [:] }
        return Dictionary(uniqueKeysWithValues: frame.keyColors.compactMap { midiNote, light in
            guard let keyIndex = deviceModel.lightGuideKeyIndex(forMIDINote: midiNote) else { return nil }
            return (
                keyIndex,
                MK2LightGuideColor(
                    color: KKRGB(red: light.color.red, green: light.color.green, blue: light.color.blue),
                    intensity: light.intensity
                )
            )
        })
    }

    static func performancePadLights(
        from frame: ControlSurfaceLightGuideFrame
    ) -> [Int: MK2LightGuideColor] {
        frame.padColors.mapValues {
            MK2LightGuideColor(
                color: KKRGB(red: $0.color.red, green: $0.color.green, blue: $0.color.blue),
                intensity: $0.intensity
            )
        }
    }

    private func presentRealtimeLampOverlay(
        meterFrame: ControlSurfaceMeterFrame?,
        lightGuideFrame: ControlSurfaceLightGuideFrame?,
        touchPosition: Double?
    ) {
        let overlays = Self.realtimeLampOverlays(
            meterFrame: meterFrame,
            lightGuideFrame: lightGuideFrame,
            touchPosition: touchPosition
        )
        Task { [surface] in
            await surface.presentLampOverlay(overlays.base, shift: overlays.shift)
        }
    }

    static func realtimeLampOverlays(
        meterFrame: ControlSurfaceMeterFrame?,
        lightGuideFrame: ControlSurfaceLightGuideFrame?,
        touchPosition: Double?
    ) -> (
        base: [KKMK2ButtonLED: MK2LampState2],
        shift: [KKMK2ButtonLED: MK2LampState2]
    ) {
        var baseLamps = meterFrame.map {
            CompleteControlChannelMeterMapper.lamps(for: $0, stripTouchPosition: touchPosition)
        } ?? [:]
        var shiftLamps = baseLamps
        let buttons: [KKMK2ButtonLED] = [
            .instrument1, .instrument2, .instrument3, .instrument4,
            .instrument5, .instrument6, .instrument7, .instrument8,
        ]
        for (instrumentIndex, light) in lightGuideFrame?.activeInstrumentColors ?? [:] {
            guard instrumentIndex >= 0, instrumentIndex < 16 else { continue }
            let button = buttons[instrumentIndex % buttons.count]
            let lamp = MK2LampState2.on(
                KKRGB(red: light.color.red, green: light.color.green, blue: light.color.blue),
                intensity: 3
            )
            if instrumentIndex < buttons.count {
                baseLamps[button] = lamp
            } else {
                shiftLamps[button] = lamp
            }
        }
        return (baseLamps, shiftLamps)
    }

    /// A-H is an attack cue, not another sustained-note guide. Pads and keys
    /// stay lit for the complete audible tone; group buttons return to their
    /// scene-owned selected/available brightness after this short accent.
    private func scheduleInstrumentActivityClear(generation: UInt64) {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled else { return }
            self?.clearInstrumentActivity(generation: generation)
        }
    }

    private func clearInstrumentActivity(generation: UInt64) {
        stateLock.lock()
        guard instrumentActivityGeneration == generation,
              var lightGuideFrame = storedLightGuideFrame
        else {
            stateLock.unlock()
            return
        }
        lightGuideFrame.activeInstrumentColors = [:]
        storedLightGuideFrame = lightGuideFrame
        let meterFrame = storedMeterFrame
        let touchPosition = storedStripTouchPosition
        stateLock.unlock()
        presentRealtimeLampOverlay(
            meterFrame: meterFrame,
            lightGuideFrame: lightGuideFrame,
            touchPosition: touchPosition
        )
    }

    func storedInstrumentActivityForTesting() -> [Int: ControlLightGuideColor] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return storedLightGuideFrame?.activeInstrumentColors ?? [:]
    }

    private func publish(_ state: ControlSurfaceConnectionState) {
        stateLock.lock()
        storedConnectionState = state
        stateLock.unlock()
        connectionContinuation.yield(state)
    }

    private func storeDeviceProjection(
        model: KompleteKontrolDeviceModel?,
        capabilities: ControlSurfaceDeviceCapabilities
    ) {
        stateLock.lock()
        storedDeviceModel = model
        storedDeviceCapabilities = capabilities
        performancePadSynthesizer.reset()
        stateLock.unlock()
    }

    private var isPadOnlyDevice: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return storedDeviceCapabilities.padCount > 0 && storedDeviceCapabilities.keyCount == 0
    }

    func configurePerformancePadInputForTesting() {
        storeDeviceProjection(
            model: nil,
            capabilities: ControlSurfaceDeviceCapabilities(
                screenCount: 2,
                keyCount: 0,
                padCount: 16,
                hasLightGuide: false,
                hasTouchStrip: true
            )
        )
    }

    private var deviceModel: KompleteKontrolDeviceModel? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return storedDeviceModel
    }

    func installAppEventBindings(into scene: inout MK2SurfaceScene2) {
        if scene.shift != nil {
            scene.shift?.buttonPolicy = .exclusive
        }
        // PLAY mirrors Space and starts the current pattern at row zero.
        // SHIFT+PLAY mirrors Shift-Space and starts at the current cursor/playhead.
        bind(.play, action: .command(.transportPlay), modifiers: .unmodified, into: &scene)
        bindShift(.play, action: .command(.transportRestartPosition), into: &scene)
        bind(.stop, action: .command(.transportStop), into: &scene)
        // SHIFT+REC arms recording and starts a one-bar count-in. The surface
        // resolves the modifier, so the app receives one semantic command.
        bind(.record, action: .command(.transportToggleRecord), modifiers: .unmodified, into: &scene)
        bindShift(.record, action: .command(.transportRecordCountIn), into: &scene)
        bind(.loop, action: .command(.transportToggleLoop), into: &scene)
        bind(.metro, action: .command(.transportToggleMetronome), into: &scene)
        bind(.clear, action: .command(.clearCell), modifiers: .unmodified, into: &scene)
        bindShift(.clear, action: .command(.clearCurrentPattern), into: &scene)
        bind(.m, action: .command(.toggleChannelMute), into: &scene)
        bind(.s, action: .command(.toggleChannelSolo), into: &scene)
        bind(.pageLeft, action: .page(.previous), into: &scene)
        bind(.pageRight, action: .page(.next), into: &scene)
        bind(.presetUp, action: .command(.selectPreviousInstrument), into: &scene)
        bind(.presetDown, action: .command(.selectNextInstrument), into: &scene)
        bind(.plugin, action: .scene(.plugin), into: &scene)
        bind(.pattern, action: .scene(.pattern), into: &scene)
        bind(.scene, action: .scene(.scene), into: &scene)
        bind(.track, action: .scene(.track), into: &scene)
        bind(.browser, action: .scene(.browser), into: &scene)
        bind(.mixer, action: .scene(.mixer), into: &scene)
        bind(.midi, action: .scene(.midi), into: &scene)
        bind(.setup, action: .scene(.setup), into: &scene)
        bind(.fixedVel, action: .toggleFixedVelocity, into: &scene)
        bind(.keyMode, action: .command(.toggleAuditionVoiceMode), into: &scene)
        bind(.padMode, action: .togglePerformancePadLayout, modifiers: .unmodified, into: &scene)
        bindShift(.padMode, action: .togglePerformancePadPolyphony, into: &scene)
        let instrumentButtons: [KKMK2ButtonLED] = [
            .instrument1, .instrument2, .instrument3, .instrument4,
            .instrument5, .instrument6, .instrument7, .instrument8,
        ]
        for (slot, button) in instrumentButtons.enumerated() {
            if let lamp = scene.lamps[button], lamp != .off {
                bind(
                    button,
                    action: .selectInstrument(index: slot),
                    modifiers: .unmodified,
                    into: &scene
                )
            }
            bindShift(button, action: .selectInstrument(index: slot + 8), into: &scene)
        }
        // Kit2 resolves the exclusive layer, so the app sees distinct semantic
        // buttons instead of tracking modifier state itself.
        bind(.undoRedo, action: .undo, modifiers: .unmodified, into: &scene)
        bindShift(.undoRedo, action: .redo, into: &scene)

        // Encoder ownership is scene-local. A generic raw fallback would bypass
        // the DSL's adaptive domain and make unused controls appear active.
        // Pattern/arrangement values bind through MK2EncoderDiscreteValue; the
        // instrument renderer explicitly documents its app-side adaptive scaler.
        // Fallbacks only: scenes that bind the 4-D themselves (dialog confirm,
        // selection views) keep their bindings. The 4-D push stays deliberately
        // unbound until the tracker has a real confirm context — the old "enter"
        // placeholder mapped it to cursor-field-right, which read as a bug.
        if scene.bindings.jogScroll == nil {
            scene.bindings.jogScroll = { [weak self] delta, _ in
                self?.send(.mainEncoder(delta: delta))
            }
        }
        if scene.bindings.jog == nil {
            scene.bindings.jog = { [weak self] direction in
                let actionDirection: ControlSurfaceNavigationDirection = switch direction {
                    case .up: .up
                    case .right: .right
                    case .down: .down
                    case .left: .left
                }
                self?.send(.button(action: .navigate(actionDirection), pressed: true))
            }
        }
        // Global MIDI + ribbon: no scene currently claims `bindings.midiFocus`, so every
        // keybed event, synthesized pad event, and touch-strip move reaches the app here.
        scene.bindings.midi = { [weak self] event in
            self?.handleMIDI(event)
        }
        scene.bindings.pad = { [weak self] event in
            self?.handlePerformancePad(event)
        }
        scene.bindings.strip = { [weak self] position, _ in
            self?.updateStripTouch(position)
            self?.send(.strip(value: Self.normalizedStripPosition(position)))
        }
    }

    private func handleMIDI(_ event: KKMIDIEvent) {
        // Kit2 also lowers raw MK3 pads into MIDI for generic clients. Paulinche
        // consumes the raw, typed pad seam above, so suppress that duplicate on
        // pad-only devices while retaining the ordinary KONTROL keybed path.
        if isPadOnlyDevice {
            return
        }
        switch event.kind {
            case .noteOn:
                guard let note = Note(midiNote: Int(event.note)) else { return }
                send(.noteOn(note: note, velocity: event.velocity))
            case .noteOff:
                guard let note = Note(midiNote: Int(event.note)) else { return }
                send(.noteOff(note: note))
            case .polyphonicPressure, .channelPressure:
                // Paulinche does not currently use aftertouch. Discard it here,
                // before the MainActor hop and its full hardware projection.
                break
            case .controlChange:
                send(.midiExpression(kind: .controlChange(controller: Int(event.control)), value: Int(event.controlValue)))
            case .pitchBend:
                send(.midiExpression(kind: .pitchBend, value: event.pitchBendCentered))
        }
    }

    private func handlePerformancePad(_ event: KontrolSurfacePadEvent) {
        stateLock.lock()
        let midiEvents = performancePadSynthesizer.receive(event)
        stateLock.unlock()
        for midiEvent in midiEvents {
            switch midiEvent.kind {
                case .noteOn:
                    send(.performancePad(index: event.index, phase: .down(velocity: midiEvent.velocity)))
                case .noteOff:
                    send(.performancePad(index: event.index, phase: .up))
                case .polyphonicPressure, .channelPressure, .controlChange, .pitchBend:
                    break
            }
        }
    }

    /// The strip reports 0…1024 (release = `nil`, per `MK2AnalogAssignmentTests`); normalize
    /// to the 0…1 range `ControlSurfaceEvent.strip` uses for every other continuous control.
    private static func normalizedStripPosition(_ position: Int?) -> Double {
        guard let position else { return 0 }
        return min(1, max(0, Double(position) / 1024))
    }

    /// The Aurora meter yields to a bright finger-position marker while the ribbon
    /// is touched. Release keeps the marker for a brief afterglow before restoring
    /// the underlying meter; other meter styles ignore ribbon position entirely.
    private func updateStripTouch(_ position: Int?) {
        stateLock.lock()
        stripTouchGeneration &+= 1
        let generation = stripTouchGeneration
        let frame = storedMeterFrame
        let lightGuideFrame = storedLightGuideFrame
        if let position {
            let normalized = Self.normalizedStripPosition(position)
            storedStripTouchPosition = normalized
            stateLock.unlock()
            presentRealtimeLampOverlay(
                meterFrame: frame,
                lightGuideFrame: lightGuideFrame,
                touchPosition: normalized
            )
            return
        }
        stateLock.unlock()

        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self?.clearStripTouch(generation: generation)
        }
    }

    private func clearStripTouch(generation: UInt64) {
        stateLock.lock()
        guard stripTouchGeneration == generation else {
            stateLock.unlock()
            return
        }
        storedStripTouchPosition = nil
        let frame = storedMeterFrame
        let lightGuideFrame = storedLightGuideFrame
        stateLock.unlock()
        presentRealtimeLampOverlay(
            meterFrame: frame,
            lightGuideFrame: lightGuideFrame,
            touchPosition: nil
        )
    }

    private func bind(
        _ led: KKMK2ButtonLED,
        action: ControlSurfaceAction,
        modifiers: MK2InputBindings2.ModifierRequirement = .any,
        into scene: inout MK2SurfaceScene2
    ) {
        scene.bindings.onPress(led, modifiers: modifiers) { [weak self] in
            self?.send(.button(action: action, pressed: true))
        }
    }

    /// Installs an alternate only when the scene advertises it with a live lamp.
    /// Under the exclusive policy, absence (or `.off`) means dark and inert.
    private func bindShift(
        _ led: KKMK2ButtonLED,
        action: ControlSurfaceAction,
        into scene: inout MK2SurfaceScene2
    ) {
        guard var layer = scene.shift,
              let lamp = layer.lamps[led], lamp != .off else { return }
        layer.bindings.onPress(led) { [weak self] in
            self?.send(.button(action: action, pressed: true))
        }
        scene.shift = layer
    }

    func sendEventForTesting(_ event: ControlSurfaceEvent) {
        send(event)
    }

    private func send(_ event: ControlSurfaceEvent) {
        // Encoder rotation coalesces instead of queueing: while the main actor
        // works off one step, further deltas merge under the lock — and a
        // direction reversal numerically cancels the not-yet-delivered ones.
        // Without this, a fast turn queues one main-actor hop per step and the
        // reversal executes seconds late behind stale steps (bench 2026-08-04:
        // 3.5 s reversal lag at ~53 ms/step in a debug build).
        if case let .encoder(index, delta) = event {
            stateLock.lock()
            pendingEncoderDeltas[index, default: 0] += delta
            let alreadyScheduled = encoderDeliveryScheduled
            encoderDeliveryScheduled = true
            stateLock.unlock()
            guard !alreadyScheduled else { return }
            Task { @MainActor [weak self] in
                self?.deliverPendingEncoderEvents()
            }
            return
        }
        Task { @MainActor [weak self] in
            // Preserve ordering: pending rotation precedes any later event.
            self?.deliverPendingEncoderEvents()
            self?.eventSink(event)
        }
    }

    @MainActor
    private func deliverPendingEncoderEvents() {
        while true {
            stateLock.lock()
            let batch = pendingEncoderDeltas.sorted { $0.key < $1.key }
            pendingEncoderDeltas.removeAll(keepingCapacity: true)
            if batch.isEmpty {
                encoderDeliveryScheduled = false
                stateLock.unlock()
                return
            }
            stateLock.unlock()
            for (index, delta) in batch where delta != 0 {
                eventSink(.encoder(index: index, delta: delta))
            }
        }
    }

    static func controlSurfaceDeviceInfo(
        nativeDeviceInfo: KKDeviceInfo?,
        profile: KontrolDeviceProfile?
    ) -> ControlSurfaceDeviceInfo {
        if let profile {
            return ControlSurfaceDeviceInfo(
                name: profile.name,
                firmwareVersion: nativeDeviceInfo?.firmwareVersionString,
                capabilities: ControlSurfaceDeviceCapabilities(
                    screenCount: profile.capabilities.screenCount,
                    keyCount: profile.capabilities.keyCount,
                    padCount: profile.capabilities.padCount,
                    hasLightGuide: profile.capabilities.hasLightGuide,
                    hasTouchStrip: profile.capabilities.hasTouchStrip
                )
            )
        }
        if let nativeDeviceInfo {
            return ControlSurfaceDeviceInfo(
                name: nativeDeviceInfo.name,
                firmwareVersion: nativeDeviceInfo.firmwareVersionString,
                capabilities: ControlSurfaceDeviceCapabilities(
                    screenCount: nativeDeviceInfo.screenCount,
                    keyCount: nativeDeviceInfo.keyCount,
                    padCount: nativeDeviceInfo.padCount,
                    hasLightGuide: nativeDeviceInfo.keyCount > 0,
                    hasTouchStrip: true
                )
            )
        }
        return .legacyKompleteKontrol
    }

    static func connectionState(
        from state: MK2SurfaceConnection2,
        device: ControlSurfaceDeviceInfo? = nil
    ) -> ControlSurfaceConnectionState {
        switch state {
            case .stopped:
                .stopped
            case .connected:
                .connected(device: device ?? .legacyKompleteKontrol)
            case let .deviceOffline(message):
                .hardwareOffline(message: message)
            case let .retrying(message):
                .retrying(message: message)
            case .evicted:
                .retrying(message: "CompleteControl surface was taken over by another client")
        }
    }
}
