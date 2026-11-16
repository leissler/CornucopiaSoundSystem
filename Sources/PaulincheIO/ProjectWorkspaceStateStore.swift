import CryptoKit
import Foundation
import PaulincheCore

/// Machine-local editor position for one native project. This deliberately
/// stays outside the `.paulinche` file so navigation never dirties song data.
public struct ProjectWorkspaceState: Codable, Equatable, Sendable {
    public var selectedPatternID: Pattern.ID?
    public var cursor: TrackerCursor
    public var selectedInstrument: Int?
    public var selectedInstrumentID: UUID?
    public var referenceVideo: ReferenceVideoAttachment?

    public init(
        selectedPatternID: Pattern.ID?,
        cursor: TrackerCursor,
        selectedInstrument: Int?,
        selectedInstrumentID: UUID?,
        referenceVideo: ReferenceVideoAttachment? = nil
    ) {
        self.selectedPatternID = selectedPatternID
        self.cursor = cursor
        self.selectedInstrument = selectedInstrument
        self.selectedInstrumentID = selectedInstrumentID
        self.referenceVideo = referenceVideo
    }

    /// Resolves stored identities against the current song and clamps stale
    /// row, channel, order, and instrument indices to safe values.
    public func normalized(for song: PaulincheSong) -> ProjectWorkspaceState {
        let resolvedOrder: Int
        if song.orders.isEmpty {
            resolvedOrder = 0
        } else if let selectedPatternID,
                  song.orders.indices.contains(cursor.order),
                  song.orders[cursor.order].patternID == selectedPatternID {
            resolvedOrder = cursor.order
        } else if let selectedPatternID,
                  let matchingOrder = song.orders.firstIndex(where: { $0.patternID == selectedPatternID }) {
            resolvedOrder = matchingOrder
        } else {
            resolvedOrder = min(max(0, cursor.order), song.orders.count - 1)
        }

        let resolvedPatternID = song.orders.indices.contains(resolvedOrder)
            ? song.orders[resolvedOrder].patternID
            : nil
        let resolvedPattern = resolvedPatternID.flatMap { patternID in
            song.patterns.first { $0.id == patternID }
        }
        let rowCount = max(1, resolvedPattern?.rows.count ?? 1)
        let channelCount = max(1, resolvedPattern?.rows.first?.cells.count ?? song.channelCount)
        let resolvedCursor = TrackerCursor(
            order: resolvedOrder,
            row: min(max(0, cursor.row), rowCount - 1),
            channel: min(max(0, cursor.channel), channelCount - 1),
            field: cursor.field
        )

        let resolvedInstrument: Int?
        if let selectedInstrument,
           song.instruments.indices.contains(selectedInstrument),
           selectedInstrumentID == nil || song.instruments[selectedInstrument].id == selectedInstrumentID {
            resolvedInstrument = selectedInstrument
        } else if let selectedInstrumentID {
            resolvedInstrument = song.instruments.firstIndex { $0.id == selectedInstrumentID }
        } else {
            resolvedInstrument = nil
        }

        return ProjectWorkspaceState(
            selectedPatternID: resolvedPatternID,
            cursor: resolvedCursor,
            selectedInstrument: resolvedInstrument,
            selectedInstrumentID: resolvedInstrument.map { song.instruments[$0].id },
            referenceVideo: referenceVideo
        )
    }
}

public enum ProjectWorkspaceStateStore {
    public enum StoreError: Error, Equatable {
        case unsupportedVersion(Int)
        case projectIdentityMismatch
    }

    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Paulinche/Workspace", isDirectory: true)
    }

    public static func load(
        for projectURL: URL,
        directory: URL = defaultDirectory
    ) throws -> ProjectWorkspaceState? {
        let fileURL = stateFileURL(for: projectURL, directory: directory)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let stored = try JSONDecoder().decode(StoredState.self, from: Data(contentsOf: fileURL))
        guard stored.formatVersion == currentFormatVersion else {
            throw StoreError.unsupportedVersion(stored.formatVersion)
        }
        guard stored.projectPath == canonicalProjectPath(projectURL) else {
            throw StoreError.projectIdentityMismatch
        }
        return stored.editorState
    }

    public static func save(
        _ editorState: ProjectWorkspaceState,
        for projectURL: URL,
        directory: URL = defaultDirectory
    ) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stored = StoredState(
            formatVersion: currentFormatVersion,
            projectPath: canonicalProjectPath(projectURL),
            editorState: editorState
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(stored)
        try data.write(to: stateFileURL(for: projectURL, directory: directory), options: .atomic)
    }

    private struct StoredState: Codable {
        var formatVersion: Int
        var projectPath: String
        var editorState: ProjectWorkspaceState
    }

    private static let currentFormatVersion = 1

    private static func stateFileURL(for projectURL: URL, directory: URL) -> URL {
        let digest = SHA256.hash(data: Data(canonicalProjectPath(projectURL).utf8))
        let key = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(key).json")
    }

    private static func canonicalProjectPath(_ projectURL: URL) -> String {
        projectURL.standardizedFileURL.path
    }
}
