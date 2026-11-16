import Foundation
import Observation
import PaulincheIO

/// Isolated from the video-window shell so preview telemetry only invalidates
/// the start-selection controls and their time display.
@MainActor
@Observable
final class ReferenceVideoStartSelection {
    private(set) var isActive = false
    private(set) var isPlaying = false
    private(set) var seconds: Double = 0
    private(set) var zeroSeconds: Double = 0
    private(set) var isSaved = false
    private(set) var errorMessage: String?

    func begin(at seconds: Double) {
        isActive = true
        isPlaying = false
        self.seconds = seconds
        errorMessage = nil
    }

    func setPosition(_ seconds: Double) {
        if self.seconds != seconds { self.seconds = seconds }
    }

    func setPlaying(_ playing: Bool) { isPlaying = playing }

    func finish() {
        isActive = false
        isPlaying = false
    }

    func restore(zeroSeconds: Double, isSaved: Bool) {
        self.zeroSeconds = zeroSeconds
        self.isSaved = isSaved
        errorMessage = nil
    }

    func report(_ error: Error) {
        if let error = error as? ReferenceVideoCueStore.StoreError {
            errorMessage = switch error {
                case .videoChanged: VideoStrings.text("The saved start belongs to a different version of this video. Choose the start again.")
                case .unsupportedVersion: VideoStrings.text("This video start was saved by an unsupported version.")
                case .invalidPosition: VideoStrings.text("Choose a position before the end of the video.")
            }
        } else {
            errorMessage = error.localizedDescription
        }
    }
}
