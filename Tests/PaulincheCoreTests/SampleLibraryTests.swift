import XCTest
@testable import PaulincheCore

final class SampleLibraryTests: XCTestCase {
    func testDefaultLibraryContainsImportedMODBank() {
        let library = BuiltInSampleBanks.emptyDefaults

        XCTAssertNotNil(library.bank(id: BuiltInSampleBanks.importedMODBankID))
        XCTAssertNotNil(library.bank(id: BuiltInSampleBanks.importedXMBankID))
    }

    func testSampleLibraryQueryFiltersByBankTagAndText() {
        let library = SampleLibrary(banks: [
            SampleBank(id: "drums", name: "Amiga Drums", category: "Drums", samples: [
                SampleLibraryEntry(id: "kick", name: "Deep Kick", relativePath: "kick.wav", tags: ["kick", "low"]),
                SampleLibraryEntry(id: "snare", name: "Bright Snare", relativePath: "snare.wav", tags: ["snare"]),
            ]),
        ])

        let result = library.samples(matching: SampleLibraryQuery(bankID: "drums", tag: "kick", text: "deep"))

        XCTAssertEqual(result.map(\.id), ["kick"])
    }
}
