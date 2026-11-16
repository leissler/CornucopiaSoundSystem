import Foundation
import PaulincheCore

public enum SampleLibraryManifestCodec {
    public static func load(from url: URL) throws -> SampleLibrary {
        let data = try Data(contentsOf: url)
        return try decode(data)
    }

    public static func save(_ library: SampleLibrary, to url: URL) throws {
        try encode(library).write(to: url, options: [.atomic])
    }

    public static func encode(_ library: SampleLibrary) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(library)
    }

    public static func decode(_ data: Data) throws -> SampleLibrary {
        try JSONDecoder().decode(SampleLibrary.self, from: data)
    }
}
