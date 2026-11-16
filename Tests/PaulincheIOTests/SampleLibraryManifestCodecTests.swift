import XCTest
import PaulincheCore
@testable import PaulincheIO

final class SampleLibraryManifestCodecTests: XCTestCase {
    func testManifestRoundTrip() throws {
        let library = SampleLibrary(banks: [
            SampleBank(id: "fx", name: "Noise And FX", category: "FX", samples: [
                SampleLibraryEntry(id: "zap", name: "Zap", relativePath: "zap.wav", tags: ["fx"])
            ])
        ])

        let decoded = try SampleLibraryManifestCodec.decode(SampleLibraryManifestCodec.encode(library))

        XCTAssertEqual(decoded, library)
    }
}
