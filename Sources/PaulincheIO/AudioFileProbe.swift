import AVFoundation
import Foundation

public enum AudioFileProbe {
    public static func duration(of url: URL) -> TimeInterval? {
        guard let file = try? AVAudioFile(forReading: url),
              file.fileFormat.sampleRate > 0,
              file.length > 0
        else { return nil }

        return TimeInterval(file.length) / file.fileFormat.sampleRate
    }
}
