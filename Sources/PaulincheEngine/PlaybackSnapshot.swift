import Foundation
import PaulincheCore

public struct PlaybackSnapshot: Equatable, Sendable {
    public var song: PaulincheSong
    public var order: Int
    public var row: Int

    public init(song: PaulincheSong, order: Int = 0, row: Int = 0) {
        self.song = song
        self.order = max(0, order)
        self.row = max(0, row)
    }
}

public struct TrackerRenderPosition: Equatable, Sendable {
    public var order: Int
    public var row: Int
    public var tick: Int

    public init(order: Int = 0, row: Int = 0, tick: Int = 0) {
        self.order = order
        self.row = row
        self.tick = tick
    }
}

public final class PaulinchePlaybackEngine: @unchecked Sendable {
    private var snapshot: PlaybackSnapshot?

    public init() {}

    public func publish(_ snapshot: PlaybackSnapshot) {
        self.snapshot = snapshot
    }

    public func currentSnapshot() -> PlaybackSnapshot? {
        snapshot
    }
}
