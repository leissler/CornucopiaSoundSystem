import Foundation

// Compile alongside Sources/PaulincheCore/*.swift (see README.md).
@main
enum EnchantedLandStudy {
    static let transferFile = "Enchanted Land - Hippel Transfer.paulinche"
    static let remixFile = "Enchanted Land - Cornucopia Remix.paulinche"

    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("enchanted-land: \(error)\n".utf8))
            Foundation.exit(1)
        }
    }

    static func run() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--help" || arguments.first == "-h" {
            print("Usage: enchanted-land <enchanted land (1).hipc> [OUTPUT-DIRECTORY]")
            print("Transfers sub-song 1 of the COSO module into a native song and writes")
            print("'\(transferFile)' plus '\(remixFile)'.")
            return
        }
        guard (1...2).contains(arguments.count), arguments.allSatisfy({ !$0.hasPrefix("-") }) else {
            FileHandle.standardError.write(Data("Usage: enchanted-land <module.hipc> [OUTPUT-DIRECTORY]\n".utf8))
            Foundation.exit(2)
        }
        let output = URL(fileURLWithPath: arguments.count == 2 ? arguments[1] : "Studies/EnchantedLand", isDirectory: true)
        let module = try HippelCOSOModule(data: Data(contentsOf: URL(fileURLWithPath: arguments[0])))
        let timeline = try HippelSequencer.play(module, song: 0)

        var ids = DeterministicIDs()
        let transfer = try HippelSongTransfer(module: module, timeline: timeline, voicing: EnchantedLandVoicing.voicing)
            .run(title: "Enchanted Land (Jochen Hippel) - Transfer", ids: &ids)
        try save(transfer.song, to: output.appendingPathComponent(transferFile))
        print("Transfer:")
        transfer.report.forEach { print("  " + $0) }

        var remixIDs = DeterministicIDs(prefix: "454E4348-414E-5445-4452")
        let remix = try EnchantedLandRemix.make(from: transfer, ids: &remixIDs)
        try save(remix.song, to: output.appendingPathComponent(remixFile))
        print("Remix:")
        remix.report.forEach { print("  " + $0) }
    }

    private static func save(_ song: PaulincheSong, to url: URL) throws {
        let data = try PaulincheProjectCodec.encode(song)
        let decoded = try PaulincheProjectCodec.decode(data)
        precondition(decoded == song, "codec round trip changed the song")
        try data.write(to: url, options: .atomic)
        print("Saved \(url.path)")
    }
}
