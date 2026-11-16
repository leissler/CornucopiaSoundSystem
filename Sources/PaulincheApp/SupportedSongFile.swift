import Foundation
import PaulincheIO
import UniformTypeIdentifiers

extension UTType {
    static var amigaMOD: UTType {
        UTType(importedAs: "org.protracker.mod")
    }

    static var fastTrackerXM: UTType {
        UTType(importedAs: "org.fasttracker.xm")
    }

    static var screamTrackerS3M: UTType {
        UTType(importedAs: "org.screamtracker.s3m")
    }

    static var paulincheProject: UTType {
        UTType(exportedAs: "media.vanille.paulinche.project")
    }

    static var paulincheOCSPackage: UTType {
        UTType(exportedAs: "media.vanille.paulinche.ocs-package")
    }

    static var paulincheOCSTestProject: UTType {
        UTType(exportedAs: "media.vanille.paulinche.ocs-test")
    }
}

enum SupportedSongFile: Equatable {
    case module(ModuleFormat)
    case project

    enum ModuleFormat: String, Equatable {
        case mod
        case xm
        case s3m
    }

    static let readableContentTypes: [UTType] = [.paulincheProject, .amigaMOD, .fastTrackerXM, .screamTrackerS3M]
    static let dropContentTypes: [UTType] = [.fileURL]

    static func kind(for url: URL) -> SupportedSongFile? {
        switch url.pathExtension.lowercased() {
            case "paulinche":
                return .project
            case "mod":
                return .module(.mod)
            case "xm":
                return .module(.xm)
            case "s3m":
                return .module(.s3m)
            default:
                return nil
        }
    }

    var recentKind: RecentSongItem.Kind {
        switch self {
            case .project:
                .project
            case .module(.mod):
                .mod
            case .module(.xm):
                .xm
            case .module(.s3m):
                .s3m
        }
    }

    var actionName: String {
        switch self {
            case .project:
                "Open Project"
            case .module(.mod):
                "Import MOD"
            case .module(.xm):
                "Import XM"
            case .module(.s3m):
                "Import S3M"
        }
    }

    var windowFormatLabel: String {
        switch self {
            case .project:
                ".PAULINCHE"
            case .module(.mod):
                ".MOD"
            case .module(.xm):
                ".XM"
            case .module(.s3m):
                ".S3M"
        }
    }
}

enum SupportedAudioSampleFile {
    static let wavContentType = UTType(filenameExtension: "wav") ?? .audio
    static let dropContentTypes: [UTType] = [.fileURL, .url, .audio, .data]
    static let sliceEditorAutoOpenDurationThreshold: TimeInterval = 10
    /// Amiga chip RAM (512 KB–1 MB) and 8-bit mono OCS playback make anything
    /// this long impractical as an instrument sample outright — flagged in the
    /// Library browser so it's visible before import, not just after.
    static let ocsIncompatibleDurationThreshold: TimeInterval = 20

    private static let likelyExtensions: Set<String> = [
        "aac",
        "aif",
        "aifc",
        "aiff",
        "au",
        "caf",
        "flac",
        "m4a",
        "mp3",
        "snd",
        "wav",
        "wave",
    ]

    static func isLikelyAudioSample(_ url: URL) -> Bool {
        likelyExtensions.contains(url.pathExtension.lowercased())
    }

    static func isImportableAudioSample(_ url: URL) -> Bool {
        duration(of: url) != nil
    }

    static func duration(of url: URL) -> TimeInterval? {
        guard isLikelyAudioSample(url) else { return nil }
        return AudioFileProbe.duration(of: url)
    }

    static func shouldOpenSliceEditor(for url: URL) -> Bool {
        guard let duration = duration(of: url) else { return false }
        return duration >= sliceEditorAutoOpenDurationThreshold
    }
}
