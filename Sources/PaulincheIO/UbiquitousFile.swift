import Foundation

/// Helpers for files that may live in iCloud Drive. Such items can be dataless
/// placeholders until downloaded, should be read/written through file
/// coordination so the app and the sync daemon don't interleave, and can carry
/// unresolved conflict versions after concurrent edits on multiple machines.
/// All helpers degrade to plain local-file behavior for non-iCloud URLs.
public enum UbiquitousFile {
    public enum DownloadError: LocalizedError {
        case timedOut(URL)

        public var errorDescription: String? {
            switch self {
                case let .timedOut(url):
                    "\(url.lastPathComponent) did not finish downloading from iCloud in time"
            }
        }
    }

    /// True when the URL points at an iCloud item whose content is not fully
    /// available locally yet.
    public static func needsDownload(_ url: URL) -> Bool {
        // Resource values are cached per URL instance; use a fresh one so
        // repeated polling observes progress.
        let freshURL = URL(fileURLWithPath: url.path)
        guard let values = try? freshURL.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              values.isUbiquitousItem == true
        else { return false }
        return values.ubiquitousItemDownloadingStatus != .current
    }

    /// Triggers the download of a dataless iCloud item and waits until its
    /// content is locally available.
    public static func ensureDownloaded(_ url: URL, timeout: TimeInterval = 30) async throws {
        guard needsDownload(url) else { return }
        try FileManager.default.startDownloadingUbiquitousItem(at: url)
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            try await Task.sleep(for: .milliseconds(250))
            guard needsDownload(url) else { return }
        }
        throw DownloadError.timedOut(url)
    }

    public static func coordinatedRead(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var readResult: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { actualURL in
            readResult = Result { try Data(contentsOf: actualURL) }
        }
        if let coordinationError { throw coordinationError }
        return try readResult.get()
    }

    public static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeResult: Result<Void, Error> = .success(())
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: [.forReplacing], error: &coordinationError) { actualURL in
            writeResult = Result { try data.write(to: actualURL, options: [.atomic]) }
        }
        if let coordinationError { throw coordinationError }
        try writeResult.get()
    }

    public static func hasUnresolvedConflicts(at url: URL) -> Bool {
        !(NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).isEmpty
    }

    /// Keeps the currently visible file content, marks the competing iCloud
    /// versions as resolved, and removes them.
    public static func resolveConflictsKeepingCurrent(at url: URL) throws {
        for version in NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? [] {
            version.isResolved = true
        }
        try NSFileVersion.removeOtherVersionsOfItem(at: url)
    }
}
