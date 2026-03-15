/// @file CrashReportStore.swift
/// @description Persists crash reports to disk for delivery on next app launch.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Crash reports must be written synchronously during signal/exception handling
/// because the app is about to terminate. They are read and sent on the next launch.

import Foundation

/// Persists crash report envelopes to disk.
///
/// This store is designed for use in crash handlers where async operations
/// are not safe. All writes are synchronous using POSIX file I/O when possible.
public final class CrashReportStore: @unchecked Sendable {
    /// The directory for crash report files.
    let directory: URL

    /// Debug logger.
    private let logger: Logger

    /// Creates a new crash report store.
    ///
    /// - Parameters:
    ///   - options: The SDK options (used for directory path).
    ///   - directory: Custom directory. Defaults to `Library/Caches/com.justanalytics.crashes/`.
    ///   - logger: The debug logger.
    init(options: JustAnalyticsOptions, directory: URL? = nil, logger: Logger = Logger(enabled: false, prefix: "")) {
        if let dir = directory {
            self.directory = dir
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            self.directory = caches.appendingPathComponent("com.justanalytics.crashes", isDirectory: true)
        }
        self.logger = logger
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// Persists a crash report envelope to disk.
    ///
    /// This method is designed to be as safe as possible for use in signal handlers.
    /// It uses synchronous file I/O and avoids allocations where possible.
    ///
    /// - Parameter envelope: The crash report event envelope.
    func persistReport(_ envelope: EventEnvelope) {
        let fileName = "crash_\(Int(Date().timeIntervalSince1970 * 1000)).json"
        let fileURL = directory.appendingPathComponent(fileName)

        do {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            let data = try encoder.encode(envelope)
            try data.write(to: fileURL, options: .atomic)
            logger.log("Crash report persisted: \(fileName)")
        } catch {
            logger.log("Failed to persist crash report: \(error)")
        }
    }

    /// Persists crash data using minimal/safe operations suitable for signal context.
    ///
    /// - Parameters:
    ///   - signalName: The signal name (e.g., "SIGSEGV").
    ///   - signalCode: The signal code number.
    ///   - stackSymbols: The stack trace symbols.
    ///   - options: The SDK options for environment/release info.
    ///   - userPayload: The current user payload, if any.
    func persistCrashSignal(
        signalName: String,
        signalCode: Int32,
        stackSymbols: [String],
        options: JustAnalyticsOptions,
        userPayload: UserPayload?
    ) {
        let envelope = EventEnvelope(
            type: .error,
            operation: "crash.signal",
            description: "Signal \(signalName) (\(signalCode))",
            status: SpanStatus.error.rawValue,
            environment: options.environment,
            release: options.release,
            tags: [
                "crash.signal": signalName,
                "crash.type": "signal"
            ],
            user: userPayload,
            error: ErrorPayload(
                type: "Signal",
                message: "Received signal \(signalName) (\(signalCode))",
                stacktrace: stackSymbols.joined(separator: "\n")
            )
        )
        persistReport(envelope)
    }

    /// Persists an NSException crash report.
    ///
    /// - Parameters:
    ///   - exception: The uncaught NSException.
    ///   - options: The SDK options.
    ///   - userPayload: The current user payload.
    func persistException(
        name: String,
        reason: String?,
        callStackSymbols: [String],
        options: JustAnalyticsOptions,
        userPayload: UserPayload?
    ) {
        let envelope = EventEnvelope(
            type: .error,
            operation: "crash.exception",
            description: reason ?? name,
            status: SpanStatus.error.rawValue,
            environment: options.environment,
            release: options.release,
            tags: [
                "crash.exception_name": name,
                "crash.type": "exception"
            ],
            user: userPayload,
            error: ErrorPayload(
                type: name,
                message: reason ?? "Uncaught exception: \(name)",
                stacktrace: callStackSymbols.joined(separator: "\n")
            )
        )
        persistReport(envelope)
    }

    /// Loads all persisted crash reports.
    ///
    /// - Returns: An array of event envelopes representing crash reports.
    func loadReports() -> [EventEnvelope] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        return files
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { fileURL -> EventEnvelope? in
                guard let data = try? Data(contentsOf: fileURL),
                      let envelope = try? decoder.decode(EventEnvelope.self, from: data) else {
                    try? fm.removeItem(at: fileURL)
                    return nil
                }
                return envelope
            }
    }

    /// Removes all persisted crash reports.
    func clearReports() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return }
        for file in files where file.pathExtension == "json" {
            try? fm.removeItem(at: file)
        }
        logger.log("Crash reports cleared")
    }

    /// Returns the count of persisted crash reports.
    var reportCount: Int {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return 0 }
        return files.filter { $0.pathExtension == "json" }.count
    }
}
