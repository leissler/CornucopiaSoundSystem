import PaulincheCore
import XCTest
@testable import PaulincheApp

@MainActor
final class OCSChannelLimitAppTests: XCTestCase {
    func testExportActionsRejectSevenChannelsEvenWithAnOlderCompiledPackage() {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let song = PaulincheSong(channelCount: 7, patterns: [Pattern(id: 0, channelCount: 7)])
        let actions: [() -> Void] = [
            { model.exportOCSPackageWithPanel() },
            { model.exportOCSTestProjectWithPanel(opensEmulator: true) }
        ]
        for action in actions {
            model.state.song = PaulincheSong()
            model.compileOCSPackage()
            XCTAssertNotNil(model.targetLabCompilationResult?.package)
            model.state.song = song
            action()
            XCTAssertEqual(model.targetLabReport?.status, .fail)
            XCTAssertNil(model.targetLabCompilationResult)
            XCTAssertNil(model.targetLabPackage)
            XCTAssertNil(model.lastOCSTestProjectURL)
            XCTAssertEqual(model.targetLabAssistantPage, .findings)
            XCTAssertEqual(model.state.song, song)
        }
    }

    func testSevenChannelSongRemainsLoadedWhenTargetAssistantBlocksExport() {
        let model = PaulincheAppModel()
        defer { model.stop() }
        let song = PaulincheSong(channelCount: 7, patterns: [Pattern(id: 0, channelCount: 7)])
        model.state.song = song
        model.runTargetLabCheck()
        XCTAssertEqual(model.targetLabReport?.status, .fail)
        XCTAssertTrue(model.isShowingTargetLabReport)
        XCTAssertEqual(model.targetLabAssistantPage, .findings)
        model.compileOCSPackage()
        XCTAssertNil(model.targetLabPackage)
        XCTAssertNil(model.targetLabCompilationResult?.package)
        XCTAssertEqual(model.targetLabAssistantPage, .findings)
        XCTAssertEqual(model.state.song, song)
    }
}
