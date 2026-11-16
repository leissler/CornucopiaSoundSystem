import AppKit
import AVFoundation
import AVKit
import XCTest
@testable import PaulincheApp

@MainActor
final class ReferenceVideoPerformanceTests: XCTestCase {
    func testDelayedTelemetryDoesNotInterruptContinuousVideo() async throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
        let benchmarkPath = ProcessInfo.processInfo.environment["PAULINCHE_REFERENCE_VIDEO_BENCHMARK"]
        let video = ReferenceVideoController()
        defer { video.remove() }
        video.attach(url: benchmarkPath.map { URL(fileURLWithPath: $0) } ?? fixture)
        for _ in 0..<500 where video.isLoading || video.isSeeking {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(video.errorMessage)
        var window: NSWindow?
        if benchmarkPath != nil {
            let view = AVPlayerView(frame: NSRect(x: 0, y: 0, width: 800, height: 620))
            view.controlsStyle = .none
            view.player = video.player
            let previewWindow = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            previewWindow.title = "Reference Video Benchmark"
            previewWindow.contentView = view
            previewWindow.isReleasedWhenClosed = false
            previewWindow.orderFrontRegardless()
            window = previewWindow
        }
        defer { window?.close() }
        let startSeeks = video.seekCount
        video.synchronize(songSeconds: 0, playing: true)
        // Delayed telemetry is not a transport jump: AVPlayer keeps running
        // while the main actor is busy with tracker/hardware projections.
        let clock = ContinuousClock()
        let start = clock.now
        let seconds = benchmarkPath == nil ? 1.5 : 15.0
        var updates = 0
        var maximumDrift = 0.0
        while start.duration(to: clock.now) < .seconds(seconds) {
            let delay = updates % 5 == 0 ? 250 : 16
            try await Task.sleep(for: .milliseconds(delay))
            let elapsed = start.duration(to: clock.now)
            let time = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            video.synchronize(songSeconds: time, playing: true)
            let expected = video.startSelection.zeroSeconds + time
            if !video.isSeeking {
                maximumDrift = max(maximumDrift, abs(expected - video.player.currentTime().seconds))
            }
            updates += 1
        }
        print("VIDEO_BENCHMARK updates=\(updates) seeks=\(video.seekCount - startSeeks) rateChanges=\(video.rateChangeCount) maxDrift=\(maximumDrift) priority=\(Task.currentPriority.rawValue)")
        XCTAssertLessThanOrEqual(video.seekCount - startSeeks, 1)
        XCTAssertLessThanOrEqual(video.rateChangeCount, 1)
        XCTAssertLessThan(maximumDrift, 0.15)
    }
}
