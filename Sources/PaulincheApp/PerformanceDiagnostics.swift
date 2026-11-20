import Foundation
import os

enum PaulinchePerformanceDiagnostics {
    static let log = OSLog(subsystem: "Paulinche", category: "Performance")
    private static let counters = PerformanceCounterStore()
    private static let environment = ProcessInfo.processInfo.environment
    // Arguments mirror the env switches because `open --args` cannot pass environment
    // variables to the launched process.
    private static let arguments = ProcessInfo.processInfo.arguments
    static let isCountingViewEvents = environment["PAULINCHE_PERF_VIEW_COUNTERS"] == "1"
        || arguments.contains("--perf-view-counters")
    static let isStandardErrorReportingEnabled = environment["PAULINCHE_PERF_STDERR"] == "1"
        || arguments.contains("--perf-stderr")
    private static let isMeasuring = isStandardErrorReportingEnabled
        || environment["PAULINCHE_PERF_COUNTERS"] == "1"
        || environment["PAULINCHE_PERF_SIGNPOSTS"] == "1"

    static func measure<T>(_ name: StaticString, _ work: () throws -> T) rethrows -> T {
        if isMeasuring {
            let start = DispatchTime.now().uptimeNanoseconds
            let id = OSSignpostID(log: log)
            os_signpost(.begin, log: log, name: name, signpostID: id)
            defer {
                os_signpost(.end, log: log, name: name, signpostID: id)
                counters.record(name: String(describing: name), elapsedNanoseconds: DispatchTime.now().uptimeNanoseconds - start)
            }
            return try work()
        }
        if isCountingViewEvents {
            counters.record(name: String(describing: name), elapsedNanoseconds: 0)
        }
        return try work()
    }

    static func countViewEvent(_ name: StaticString) {
        guard isCountingViewEvents else { return }
        counters.record(name: String(describing: name), elapsedNanoseconds: 0)
    }

    /// Records an externally measured duration (e.g. the projection bridge's
    /// schedule-to-render latency) into the counter aggregate.
    static func record(_ name: StaticString, nanoseconds: UInt64) {
        guard isMeasuring || isCountingViewEvents else { return }
        counters.record(name: String(describing: name), elapsedNanoseconds: nanoseconds)
    }

    /// Records timing in the counter store AND logs a diagnostic line when the
    /// closure takes longer than `thresholdMs`, so per-row stalls during
    /// playback surface in the perf stderr/file output without drowning the log
    /// on cheap rows. The counter entry ensures the operation also appears in
    /// the dumpSummary aggregate table.
    static func measureAndReport<T>(
        _ name: StaticString,
        thresholdMs: Double = 5,
        context: String = "",
        _ work: () throws -> T
    ) rethrows -> T {
        guard isMeasuring || isStandardErrorReportingEnabled || isCountingViewEvents else {
            return try work()
        }
        let start = DispatchTime.now().uptimeNanoseconds
        defer {
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            if isMeasuring || isCountingViewEvents {
                counters.record(name: String(describing: name), elapsedNanoseconds: elapsed)
            }
            if isStandardErrorReportingEnabled {
                let elapsedMs = Double(elapsed) / 1_000_000
                if elapsedMs >= thresholdMs {
                    let tag = context.isEmpty ? "" : " \(context)"
                    diagnosticLine("SLOW \(name)\(tag): \(String(format: "%.1f", elapsedMs))ms")
                }
            }
        }
        return try work()
    }

    /// Async variant of `measureAndReport` for use in `Task` contexts.
    static func measureAndReportAsync<T>(
        _ name: StaticString,
        thresholdMs: Double = 5,
        context: String = "",
        _ work: () async throws -> T
    ) async rethrows -> T {
        guard isMeasuring || isStandardErrorReportingEnabled || isCountingViewEvents else {
            return try await work()
        }
        let start = DispatchTime.now().uptimeNanoseconds
        defer {
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            if isMeasuring || isCountingViewEvents {
                counters.record(name: String(describing: name), elapsedNanoseconds: elapsed)
            }
            if isStandardErrorReportingEnabled {
                let elapsedMs = Double(elapsed) / 1_000_000
                if elapsedMs >= thresholdMs {
                    let tag = context.isEmpty ? "" : " \(context)"
                    diagnosticLine("SLOW \(name)\(tag): \(String(format: "%.1f", elapsedMs))ms")
                }
            }
        }
        return try await work()
    }

    static func dumpSummary(reason: String) {
        let lines = counters.summaryLines(reason: reason)
        guard !lines.isEmpty else { return }
        let output = lines.joined(separator: "\n") + "\n"
        write(output)
        outputWriter.drain()
    }

    static func diagnosticLine(_ message: String) {
        guard isStandardErrorReportingEnabled else { return }
        write("[PaulinchePerf] \(message)\n")
    }

    private static let outputWriter: PerformanceOutputWriter = {
        let argumentPath = arguments.firstIndex(of: "--perf-file").flatMap { index in
            arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
        }
        return PerformanceOutputWriter(path: environment["PAULINCHE_PERF_FILE"] ?? argumentPath)
    }()

    private static func write(_ output: String) {
        outputWriter.write(output)
    }
}

/// Off-main, keep-open writer for the perf output. The former
/// open-seek-write-close per line ran synchronously on whichever thread hit
/// a SLOW threshold — extra file I/O exactly when things were already slow
/// (819 lines in the 2026-07-22 stutter session). Same philosophy as the log
/// ring buffer: reporting must never perturb the thing it reports on.
/// The file rotates per session; the previous session survives as
/// "<path>.previous" for post-mortems.
private final class PerformanceOutputWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "paulinche.perf-output", qos: .utility)
    private let path: String?
    private var handle: FileHandle?
    private var didPrepare = false

    init(path: String?) {
        self.path = path
    }

    func write(_ output: String) {
        queue.async { [self] in
            let data = Data(output.utf8)
            guard let path else {
                FileHandle.standardError.write(data)
                return
            }
            if !didPrepare {
                didPrepare = true
                let manager = FileManager.default
                if manager.fileExists(atPath: path) {
                    let previous = path + ".previous"
                    try? manager.removeItem(atPath: previous)
                    try? manager.moveItem(atPath: path, toPath: previous)
                }
                manager.createFile(atPath: path, contents: nil)
                handle = FileHandle(forWritingAtPath: path)
            }
            guard let handle else {
                FileHandle.standardError.write(data)
                return
            }
            try? handle.write(contentsOf: data)
        }
    }

    /// Drains queued lines — the quit-path summary must reach disk before the
    /// process exits.
    func drain() {
        queue.sync {}
    }
}

private final class PerformanceCounterStore: @unchecked Sendable {
    private struct Counter {
        var count = 0
        var totalNanoseconds: UInt64 = 0
        var maxNanoseconds: UInt64 = 0
    }

    private let lock = NSLock()
    private var counters: [String: Counter] = [:]

    func record(name: String, elapsedNanoseconds: UInt64) {
        lock.lock()
        var counter = counters[name] ?? Counter()
        counter.count += 1
        counter.totalNanoseconds += elapsedNanoseconds
        counter.maxNanoseconds = max(counter.maxNanoseconds, elapsedNanoseconds)
        counters[name] = counter
        lock.unlock()
    }

    func summaryLines(reason: String) -> [String] {
        lock.lock()
        let snapshot = counters
        lock.unlock()

        guard !snapshot.isEmpty else { return [] }
        var lines = ["Paulinche performance summary: \(reason)"]
        lines.append("\(Self.padded("name", to: 34)) \(Self.padded("count", to: 8)) \(Self.padded("total_ms", to: 12)) \(Self.padded("avg_ms", to: 12)) \(Self.padded("max_ms", to: 12))")
        for (name, counter) in snapshot.sorted(by: { lhs, rhs in
            if lhs.value.totalNanoseconds == rhs.value.totalNanoseconds {
                return lhs.key < rhs.key
            }
            return lhs.value.totalNanoseconds > rhs.value.totalNanoseconds
        }) {
            let totalMilliseconds = Double(counter.totalNanoseconds) / 1_000_000
            let averageMilliseconds = counter.count == 0 ? 0 : totalMilliseconds / Double(counter.count)
            let maxMilliseconds = Double(counter.maxNanoseconds) / 1_000_000
            lines.append(
                "\(Self.padded(name, to: 34)) \(Self.padded("\(counter.count)", to: 8)) "
                    + "\(Self.padded(String(format: "%.3f", totalMilliseconds), to: 12)) "
                    + "\(Self.padded(String(format: "%.3f", averageMilliseconds), to: 12)) "
                    + "\(Self.padded(String(format: "%.3f", maxMilliseconds), to: 12))"
            )
        }
        return lines
    }

    private static func padded(_ value: String, to width: Int) -> String {
        if value.count >= width {
            return String(value.prefix(width))
        }
        return value + String(repeating: " ", count: width - value.count)
    }
}

struct PaulincheLaunchAutomation {
    var openURL: URL?
    var shouldPlay: Bool
    var enablesMetronome: Bool
    var navigationSteps: Int
    var navigationDelayNanoseconds: UInt64

    static func current() -> PaulincheLaunchAutomation {
        let arguments = ProcessInfo.processInfo.arguments
        let environment = ProcessInfo.processInfo.environment
        let openPath = value(after: "--open", in: arguments)
            ?? environment["PAULINCHE_OPEN"]
            ?? positionalOpenPath(in: arguments)
        let delayMilliseconds = Int(value(after: "--auto-nav-delay-ms", in: arguments) ?? environment["PAULINCHE_AUTO_NAV_DELAY_MS"] ?? "16") ?? 16
        return PaulincheLaunchAutomation(
            openURL: openPath.map(URL.init(fileURLWithPath:)),
            shouldPlay: arguments.contains("--play") || environment["PAULINCHE_AUTOPLAY"] == "1",
            enablesMetronome: arguments.contains("--metronome") || environment["PAULINCHE_METRONOME"] == "1",
            navigationSteps: Int(value(after: "--auto-nav", in: arguments) ?? environment["PAULINCHE_AUTO_NAV_STEPS"] ?? "0") ?? 0,
            navigationDelayNanoseconds: UInt64(max(1, delayMilliseconds)) * 1_000_000
        )
    }

    private static func value(after name: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private static func positionalOpenPath(in arguments: [String]) -> String? {
        for argument in arguments.dropFirst() where !argument.hasPrefix("-") {
            let url = URL(fileURLWithPath: argument)
            if SupportedSongFile.kind(for: url) != nil {
                return argument
            }
        }
        return nil
    }
}
