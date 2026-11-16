import XCTest
import PaulincheCore
@testable import PaulincheControl

/// Recording double for one composite member. Connection state changes are
/// driven through `push(_:)`, mirroring how a real adapter republishes its
/// surface states.
private final class FakeControlSurfacePort: PaulincheControlSurfacePort, @unchecked Sendable {
    private let lock = NSLock()
    private var storedState: ControlSurfaceConnectionState
    private let stream: AsyncStream<ControlSurfaceConnectionState>
    private let continuation: AsyncStream<ControlSurfaceConnectionState>.Continuation

    private(set) var renderedScenes: [SurfaceScene] = []
    private(set) var renderedFrames: [ControlSurfaceFrame] = []
    private(set) var meterFrames: [ControlSurfaceMeterFrame?] = []
    private(set) var lightGuideFrames: [ControlSurfaceLightGuideFrame?] = []
    private(set) var aboutArtworks: [Data?] = []
    private(set) var confirmations: [ControlSurfaceConfirmation] = []

    init(state: ControlSurfaceConnectionState = .stopped) {
        storedState = state
        var continuation: AsyncStream<ControlSurfaceConnectionState>.Continuation!
        stream = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { continuation = $0 }
        self.continuation = continuation
    }

    func push(_ state: ControlSurfaceConnectionState) {
        lock.lock()
        storedState = state
        lock.unlock()
        continuation.yield(state)
    }

    var connectionState: ControlSurfaceConnectionState {
        lock.lock()
        defer { lock.unlock() }
        return storedState
    }

    var connectionStates: AsyncStream<ControlSurfaceConnectionState> { stream }

    func render(_ scene: SurfaceScene) {
        lock.lock()
        renderedScenes.append(scene)
        lock.unlock()
    }

    func render(_ frame: ControlSurfaceFrame) {
        lock.lock()
        renderedFrames.append(frame)
        lock.unlock()
    }

    func renderPlaybackMeters(_ frame: ControlSurfaceMeterFrame?) {
        lock.lock()
        meterFrames.append(frame)
        lock.unlock()
    }

    func renderPlaybackLightGuide(_ frame: ControlSurfaceLightGuideFrame?) {
        lock.lock()
        lightGuideFrames.append(frame)
        lock.unlock()
    }

    func showAbout(artwork: Data?) {
        lock.lock()
        aboutArtworks.append(artwork)
        lock.unlock()
    }

    func presentConfirmation(
        _ confirmation: ControlSurfaceConfirmation,
        completion: @escaping @MainActor @Sendable (ControlSurfaceConfirmationResult) -> Void
    ) {
        lock.lock()
        confirmations.append(confirmation)
        lock.unlock()
        Task { @MainActor in
            completion(.confirmed)
        }
    }
}

final class CompositeControlSurfacePortTests: XCTestCase {
    private static let kontrolDevice = ControlSurfaceDeviceInfo.legacyKompleteKontrol
    private static let maschineDevice = ControlSurfaceDeviceInfo(
        name: "MASCHINE MK3",
        capabilities: ControlSurfaceDeviceCapabilities(
            screenCount: 2,
            keyCount: 0,
            padCount: 16,
            hasLightGuide: false,
            hasTouchStrip: true
        )
    )

    private func makeComposite() -> (CompositeControlSurfacePort, FakeControlSurfacePort, FakeControlSurfacePort) {
        let kontrol = FakeControlSurfacePort()
        let maschine = FakeControlSurfacePort()
        let composite = CompositeControlSurfacePort(members: [
            .init(id: .kontrol, port: kontrol),
            .init(id: .maschine, port: maschine),
        ])
        return (composite, kontrol, maschine)
    }

    func testSceneRenderFansOutToEveryMember() {
        let (composite, kontrol, maschine) = makeComposite()
        let scene = ControlSurfaceProjector.activeScene(
            in: ControlSurfaceProjectionContext(state: PaulincheAppState())
        )

        composite.render(scene)

        XCTAssertEqual(kontrol.renderedScenes.count, 1)
        XCTAssertEqual(maschine.renderedScenes.count, 1)
        XCTAssertTrue(kontrol.renderedFrames.isEmpty, "scene fan-out must not degrade to a pre-projected frame")
    }

    func testPlaybackOverlaysFanOutToEveryMember() {
        let (composite, kontrol, maschine) = makeComposite()

        composite.renderPlaybackMeters(nil)
        composite.renderPlaybackLightGuide(nil)
        composite.showAbout(artwork: nil)

        XCTAssertEqual(kontrol.meterFrames.count, 1)
        XCTAssertEqual(maschine.meterFrames.count, 1)
        XCTAssertEqual(kontrol.lightGuideFrames.count, 1)
        XCTAssertEqual(maschine.lightGuideFrames.count, 1)
        XCTAssertEqual(kontrol.aboutArtworks.count, 1)
        XCTAssertEqual(maschine.aboutArtworks.count, 1)
    }

    func testAggregatePrefersAConnectedMember() {
        XCTAssertEqual(
            CompositeControlSurfacePort.aggregate(states: [
                .retrying(message: "daemon gone"),
                .connected(device: Self.maschineDevice),
            ]),
            .connected(device: Self.maschineDevice)
        )
        XCTAssertEqual(
            CompositeControlSurfacePort.aggregate(states: [.connecting, .retrying(message: "daemon gone")]),
            .retrying(message: "daemon gone")
        )
        XCTAssertEqual(
            CompositeControlSurfacePort.aggregate(states: [.connecting, .hardwareOffline(message: "off")]),
            .hardwareOffline(message: "off")
        )
        XCTAssertEqual(
            CompositeControlSurfacePort.aggregate(states: [.stopped, .connecting]),
            .connecting
        )
        XCTAssertEqual(CompositeControlSurfacePort.aggregate(states: [.stopped, .stopped]), .stopped)
    }

    func testFleetStateTracksMemberOrderAndConnectionCount() async {
        let (composite, kontrol, maschine) = makeComposite()
        var iterator = composite.fleetStates.makeAsyncIterator()

        kontrol.push(.connected(device: Self.kontrolDevice))
        guard let first = await iterator.next() else {
            XCTFail("fleet stream ended early")
            return
        }
        XCTAssertEqual(first.entries.map(\.id), [.kontrol, .maschine])
        XCTAssertEqual(first.connectedCount, 1)

        maschine.push(.connected(device: Self.maschineDevice))
        guard let second = await iterator.next() else {
            XCTFail("fleet stream ended early")
            return
        }
        XCTAssertEqual(second.connectedCount, 2)
        XCTAssertTrue(composite.connectionState.isConnected)
    }

    func testMemberChangeReemitsAggregateForSceneReplay() async {
        let (composite, kontrol, maschine) = makeComposite()
        var iterator = composite.connectionStates.makeAsyncIterator()

        kontrol.push(.connected(device: Self.kontrolDevice))
        let first = await iterator.next()
        XCTAssertEqual(first, .connected(device: Self.kontrolDevice))

        // The second surface reconnecting must re-emit even though the
        // aggregate is unchanged: the app resets its scene cache per emission,
        // which is how the fresh member receives the current projection.
        maschine.push(.connected(device: Self.maschineDevice))
        let second = await iterator.next()
        XCTAssertEqual(second, .connected(device: Self.kontrolDevice))
    }

    func testConfirmationGoesToTheConnectedMemberOnly() async {
        let (composite, kontrol, maschine) = makeComposite()
        maschine.push(.connected(device: Self.maschineDevice))

        let confirmation = ControlSurfaceConfirmation(
            title: "CLEAR PATTERN",
            message: ["Clear pattern 01?"],
            confirmTitle: "CLEAR"
        )
        let result = await withCheckedContinuation { continuation in
            composite.presentConfirmation(confirmation) { result in
                continuation.resume(returning: result)
            }
        }

        XCTAssertEqual(result, .confirmed)
        XCTAssertTrue(kontrol.confirmations.isEmpty)
        XCTAssertEqual(maschine.confirmations.count, 1)
    }
}
