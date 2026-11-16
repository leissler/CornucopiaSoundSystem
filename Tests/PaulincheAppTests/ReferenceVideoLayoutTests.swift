import AppKit
import SwiftUI
import XCTest
@testable import PaulincheApp

@MainActor
final class ReferenceVideoLayoutTests: XCTestCase {
    func testRenderVideoWindowAtMinimumSizeInBothAppearances() async throws {
        let model = PaulincheAppModel()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("paulinche-video-qa", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for state in ["empty", "start-picker"] {
            if state == "start-picker" {
                let fixture = try XCTUnwrap(Bundle.module.url(forResource: "long-gop", withExtension: "mp4", subdirectory: "Fixtures"))
                model.referenceVideo.attach(url: fixture)
                for _ in 0..<500 where model.referenceVideo.isLoading { try await Task.sleep(for: .milliseconds(10)) }
                model.chooseReferenceVideoStart()
            }
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let view = NSHostingView(rootView: ReferenceVideoView(model: model).environment(\.colorScheme, scheme))
                view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                view.frame = NSRect(x: 0, y: 0, width: 620, height: 680)
                view.layoutSubtreeIfNeeded()
                let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: image)
                let data = try XCTUnwrap(image.representation(using: .png, properties: [:]))
                try data.write(to: directory.appendingPathComponent("reference-video-\(state)-\(name)-\(VideoStrings.text("Reference Video") == "Referenzvideo" ? "de" : "en").png"))
            }
        }
        model.removeReferenceVideo()
    }
}
