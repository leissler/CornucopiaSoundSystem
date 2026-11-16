import Foundation
import PaulincheCore
import PaulincheIO

enum InstrumentLibraryEntryKind: String, Sendable {
    case audioSample
    case cornucopiaInstrument

    var label: String {
        switch self {
            case .audioSample:
                "Sample"
            case .cornucopiaInstrument:
                "Instrument"
        }
    }
}

enum InstrumentLibraryViewMode: String, CaseIterable, Identifiable, Sendable {
    case content
    case libraries

    var id: String { rawValue }

    var label: String {
        switch self {
            case .content:
                "Content"
            case .libraries:
                "Libraries"
        }
    }

    var systemImage: String {
        switch self {
            case .content:
                "waveform"
            case .libraries:
                "folder"
        }
    }
}

struct InstrumentLibraryEntry: Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var url: URL
    var relativePath: String
    var rootName: String
    var name: String
    var kind: InstrumentLibraryEntryKind
    var fileSize: Int64?
    var durationSeconds: TimeInterval?

    // Stored, not computed: these are derived once at scan time. As computed
    // properties they were rebuilt (formatter calls included) for every entry on
    // every search-filter pass and row render, which dominated browsing large
    // libraries.
    var searchableText: String
    var subtitle: String

    init(
        url: URL,
        rootURL: URL,
        kind: InstrumentLibraryEntryKind,
        fileSize: Int64? = nil,
        durationSeconds: TimeInterval? = nil
    ) {
        self.url = url
        self.relativePath = Self.relativePath(for: url, rootURL: rootURL)
        self.id = "\(rootURL.path)::\(relativePath)"
        self.rootName = rootURL.lastPathComponent.isEmpty ? rootURL.path : rootURL.lastPathComponent
        self.name = url.deletingPathExtension().lastPathComponent
        self.kind = kind
        self.fileSize = fileSize
        self.durationSeconds = durationSeconds
        self.searchableText = "\(name) \(rootName) \(relativePath) \(kind.label)".lowercased()

        var subtitleParts = ["\(rootName) / \(relativePath)"]
        if let fileSize, fileSize > 0 {
            subtitleParts.append(Self.formattedByteCount(fileSize))
        }
        if let durationSeconds {
            subtitleParts.append(Self.formattedDuration(durationSeconds))
        }
        self.subtitle = subtitleParts.joined(separator: " - ")
    }

    /// Longer than fits in Amiga chip RAM / 8-bit mono OCS playback — still
    /// fully usable in the app (host preview, trim-then-import), just flagged
    /// before the user commits to it. See `SupportedAudioSampleFile.ocsIncompatibleDurationThreshold`.
    var exceedsOCSDuration: Bool {
        guard let durationSeconds else { return false }
        return durationSeconds > SupportedAudioSampleFile.ocsIncompatibleDurationThreshold
    }

    private static func relativePath(for url: URL, rootURL: URL) -> String {
        let rootPath = rootURL.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath) else { return url.lastPathComponent }
        let index = path.index(path.startIndex, offsetBy: rootPath.count)
        return String(path[index...]).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func formattedByteCount(_ byteCount: Int64) -> String {
        AppUnitFormatter.protectingFinalUnitSeparator(
            in: ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
        )
    }

    private static func formattedDuration(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded()))
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}

struct InstrumentLibraryRootEntry: Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var url: URL
    var name: String
    var itemCount: Int
    var skippedCount: Int

    init(url: URL, itemCount: Int, skippedCount: Int) {
        let standardizedURL = url.standardizedFileURL
        self.id = standardizedURL.path
        self.url = standardizedURL
        self.name = standardizedURL.lastPathComponent.isEmpty ? standardizedURL.path : standardizedURL.lastPathComponent
        self.itemCount = itemCount
        self.skippedCount = skippedCount
    }

    var searchableText: String {
        "\(name) \(url.path) \(statusLabel)".lowercased()
    }

    var statusLabel: String {
        return itemCount == 1 ? "1 item" : "\(itemCount) items"
    }

    var subtitle: String {
        "\(url.path) - \(statusLabel)"
    }
}

struct InstrumentLibraryScanResult: Sendable {
    var entries: [InstrumentLibraryEntry]
    var skippedCount: Int
}

enum InstrumentLibraryScanner {
    private static let instrumentExtensions: Set<String> = [
        "cinst",
        "cornucopia",
        "cornucopia-instrument",
        "instrument",
        "paulinche-instrument",
        "paulincheinstrument",
        "pcinst",
    ]

    static func entryKind(for url: URL) -> InstrumentLibraryEntryKind? {
        if SupportedAudioSampleFile.isImportableAudioSample(url) {
            return .audioSample
        }
        if instrumentExtensions.contains(url.pathExtension.lowercased()) {
            return .cornucopiaInstrument
        }
        return nil
    }

    static func scan(rootURL: URL) -> InstrumentLibraryScanResult {
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return InstrumentLibraryScanResult(entries: [], skippedCount: 0)
        }

        var entries: [InstrumentLibraryEntry] = []
        var skippedCount = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isHiddenKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  values.isHidden != true
            else { continue }

            // Reads the duration directly instead of going through entryKind()'s
            // isImportableAudioSample(), which would open the same AVAudioFile a
            // second time just to throw the duration away.
            if let duration = SupportedAudioSampleFile.duration(of: url) {
                entries.append(InstrumentLibraryEntry(
                    url: url,
                    rootURL: rootURL,
                    kind: .audioSample,
                    fileSize: values.fileSize.map(Int64.init),
                    durationSeconds: duration
                ))
            } else if instrumentExtensions.contains(url.pathExtension.lowercased()) {
                entries.append(InstrumentLibraryEntry(
                    url: url,
                    rootURL: rootURL,
                    kind: .cornucopiaInstrument,
                    fileSize: values.fileSize.map(Int64.init)
                ))
            } else {
                skippedCount += 1
            }
        }

        entries.sort {
            $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }
        return InstrumentLibraryScanResult(entries: entries, skippedCount: skippedCount)
    }
}

enum InstrumentLibraryImportError: Error, LocalizedError {
    case unsupportedInstrumentFile

    var errorDescription: String? {
        switch self {
            case .unsupportedInstrumentFile:
                "Unsupported instrument file"
        }
    }
}

enum InstrumentLibraryImporter {
    static func loadInstrument(from entry: InstrumentLibraryEntry) throws -> Instrument {
        switch entry.kind {
            case .audioSample:
                var sample = try SampleImporter.importSampleInstrument(from: entry.url)
                sample.source = SampleSource(
                    kind: .library,
                    sourceID: entry.relativePath,
                    detail: entry.url.path
                )
                return .sample(sample)
            case .cornucopiaInstrument:
                return try loadInstrumentFile(from: entry.url)
        }
    }

    static func isInstrumentFile(_ url: URL) -> Bool {
        InstrumentLibraryScanner.entryKind(for: url) == .cornucopiaInstrument
    }

    private static func loadInstrumentFile(from url: URL) throws -> Instrument {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        if let instrument = try? decoder.decode(Instrument.self, from: data) {
            return instrument
        }
        if let sample = try? decoder.decode(SampleInstrument.self, from: data) {
            return .sample(sample)
        }
        if let wavetable = try? decoder.decode(WavetableInstrument.self, from: data) {
            return .wavetable(wavetable)
        }
        throw InstrumentLibraryImportError.unsupportedInstrumentFile
    }
}
