import Foundation
import PaulincheCore

public enum ProjectStore {
    // Coordinated I/O keeps project files safe when they live in iCloud Drive;
    // for plain local files it behaves like a direct read/write.
    public static func load(from url: URL) throws -> PaulincheSong {
        try PaulincheProjectCodec.decode(UbiquitousFile.coordinatedRead(url))
    }

    public static func save(_ song: PaulincheSong, to url: URL) throws {
        try UbiquitousFile.coordinatedWrite(PaulincheProjectCodec.encode(song), to: url)
    }
}
