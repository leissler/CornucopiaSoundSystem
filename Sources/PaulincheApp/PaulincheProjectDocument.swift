import PaulincheCore
import SwiftUI
import UniformTypeIdentifiers

struct PaulincheProjectDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.paulincheProject] }
    static var writableContentTypes: [UTType] { [.paulincheProject] }

    var song: PaulincheSong

    init(song: PaulincheSong = PaulincheSong()) {
        self.song = song
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        song = try PaulincheProjectCodec.decode(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try PaulincheProjectCodec.encode(song))
    }
}
