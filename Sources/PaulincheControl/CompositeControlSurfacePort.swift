import Foundation

/// Drives several physical control surfaces as one app-facing port: every
/// projection and playback overlay fans out to all members, while each member
/// keeps its own connection, device identity, and rendering pipeline. A slow
/// or reconnecting member never blocks the others — fan-out is plain
/// per-member calls into ports that already do their own queueing.
public final class CompositeControlSurfacePort: PaulincheControlSurfacePort, @unchecked Sendable {
    public struct Member: Sendable {
        public let id: SurfaceID
        public let port: any PaulincheControlSurfacePort

        public init(id: SurfaceID, port: any PaulincheControlSurfacePort) {
            self.id = id
            self.port = port
        }
    }

    /// Per-surface connection states in member order, for fleet-style status UI.
    public struct FleetState: Equatable, Sendable {
        public struct Entry: Equatable, Sendable {
            public let id: SurfaceID
            public let state: ControlSurfaceConnectionState

            public init(id: SurfaceID, state: ControlSurfaceConnectionState) {
                self.id = id
                self.state = state
            }
        }

        public var entries: [Entry]

        public init(entries: [Entry]) {
            self.entries = entries
        }

        public var connectedCount: Int {
            entries.count(where: { $0.state.isConnected })
        }
    }

    private let members: [Member]
    private let stateLock = NSLock()
    private var memberStates: [SurfaceID: ControlSurfaceConnectionState]
    private var aggregateState: ControlSurfaceConnectionState = .stopped
    private let aggregateStream: AsyncStream<ControlSurfaceConnectionState>
    private var aggregateContinuation: AsyncStream<ControlSurfaceConnectionState>.Continuation?
    private let fleetStream: AsyncStream<FleetState>
    private var fleetContinuation: AsyncStream<FleetState>.Continuation?
    private var pumpTasks: [Task<Void, Never>] = []

    public init(members: [Member]) {
        precondition(!members.isEmpty, "a composite port needs at least one member")
        self.members = members
        memberStates = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.port.connectionState) })
        var aggregate: AsyncStream<ControlSurfaceConnectionState>.Continuation!
        aggregateStream = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { aggregate = $0 }
        aggregateContinuation = aggregate
        var fleet: AsyncStream<FleetState>.Continuation!
        fleetStream = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { fleet = $0 }
        fleetContinuation = fleet
        aggregateState = Self.aggregate(states: orderedStates())
        for member in members {
            let task = Task { [weak self] in
                for await state in member.port.connectionStates {
                    guard let self else { break }
                    self.update(member: member.id, state: state)
                }
            }
            pumpTasks.append(task)
        }
    }

    deinit {
        for task in pumpTasks {
            task.cancel()
        }
        aggregateContinuation?.finish()
        fleetContinuation?.finish()
    }

    // MARK: - Connection state

    public var connectionState: ControlSurfaceConnectionState {
        stateLock.lock()
        defer { stateLock.unlock() }
        return aggregateState
    }

    public var connectionStates: AsyncStream<ControlSurfaceConnectionState> { aggregateStream }

    /// Emits the per-surface states after every member change. The aggregate
    /// stream stays the port-protocol contract; this is the richer view for a
    /// device-list status presentation.
    public var fleetStates: AsyncStream<FleetState> { fleetStream }

    public var fleetState: FleetState {
        stateLock.lock()
        defer { stateLock.unlock() }
        return FleetState(entries: members.map { .init(id: $0.id, state: memberStates[$0.id] ?? .stopped) })
    }

    private func orderedStates() -> [ControlSurfaceConnectionState] {
        members.map { memberStates[$0.id] ?? .stopped }
    }

    private func update(member id: SurfaceID, state: ControlSurfaceConnectionState) {
        stateLock.lock()
        memberStates[id] = state
        let fleet = FleetState(entries: members.map { .init(id: $0.id, state: memberStates[$0.id] ?? .stopped) })
        let aggregate = Self.aggregate(states: orderedStates())
        aggregateState = aggregate
        stateLock.unlock()
        // Every member change re-emits the aggregate even when it is Equatable-
        // unchanged: the app resets its scene cache per emission, which is
        // exactly what a freshly reconnected member needs to receive the
        // current projection.
        aggregateContinuation?.yield(aggregate)
        fleetContinuation?.yield(fleet)
    }

    /// Collapses member states for consumers that expect one surface. Any
    /// connected member wins so the shared scene keeps rendering; otherwise the
    /// most actionable state (retrying > hardware off > connecting) surfaces.
    static func aggregate(states: [ControlSurfaceConnectionState]) -> ControlSurfaceConnectionState {
        if let connected = states.first(where: { $0.isConnected }) {
            return connected
        }
        if let retrying = states.first(where: { if case .retrying = $0 { true } else { false } }) {
            return retrying
        }
        if let offline = states.first(where: { if case .hardwareOffline = $0 { true } else { false } }) {
            return offline
        }
        if states.contains(.connecting) {
            return .connecting
        }
        return .stopped
    }

    // MARK: - Output fan-out

    public func render(_ scene: SurfaceScene) {
        for member in members {
            member.port.render(scene)
        }
    }

    public func render(_ frame: ControlSurfaceFrame) {
        for member in members {
            member.port.render(frame)
        }
    }

    public func renderPlaybackMeters(_ frame: ControlSurfaceMeterFrame?) {
        for member in members {
            member.port.renderPlaybackMeters(frame)
        }
    }

    public func renderPlaybackLightGuide(_ frame: ControlSurfaceLightGuideFrame?) {
        for member in members {
            member.port.renderPlaybackLightGuide(frame)
        }
    }

    public func showAbout(artwork: Data?) {
        for member in members {
            member.port.showAbout(artwork: artwork)
        }
    }

    public func presentConfirmation(
        _ confirmation: ControlSurfaceConfirmation,
        completion: @escaping @MainActor @Sendable (ControlSurfaceConfirmationResult) -> Void
    ) {
        // One surface owns the modal so exactly one completion mutates state;
        // the connected one is the surface the user is actually looking at.
        let owner = members.first(where: { $0.port.connectionState.isConnected }) ?? members[0]
        owner.port.presentConfirmation(confirmation, completion: completion)
    }
}
