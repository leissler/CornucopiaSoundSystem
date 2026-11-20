import Foundation

// Compile alongside Sources/PaulincheCore/*.swift (see README.md).
@main
enum ComposeFactoryDemos {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--help"] || arguments == ["-h"] {
            print("Usage: compose-factory-demos [OUTPUT-DIRECTORY]")
            print("Writes 'Glass Tide.paulinche' and 'Tied Lines.paulinche' (default: Sources/PaulincheIO/Resources).")
            return
        }
        guard arguments.count <= 1, arguments.first?.hasPrefix("-") != true else {
            FileHandle.standardError.write(Data("Usage: compose-factory-demos [OUTPUT-DIRECTORY]\n".utf8))
            Foundation.exit(2)
        }
        let directory = URL(fileURLWithPath: arguments.first ?? "Sources/PaulincheIO/Resources", isDirectory: true)
        do {
            for (title, song) in [(GlassTide.title, GlassTide.make()), (TiedLines.title, TiedLines.make())] {
                let data = try PaulincheProjectCodec.encode(song)
                let decoded = try PaulincheProjectCodec.decode(data)
                precondition(decoded == song, "codec round trip changed \(title)")
                let url = directory.appendingPathComponent("\(title).paulinche")
                try data.write(to: url, options: .atomic)
                let rows = song.patterns.reduce(0) { $0 + $1.rows.count }
                print("Saved \(url.path): \(rows) rows, \(rows * song.speed) PAL ticks, \(song.instruments.count) instruments")
            }
        } catch {
            FileHandle.standardError.write(Data("compose-factory-demos: \(error)\n".utf8))
            Foundation.exit(1)
        }
    }
}
