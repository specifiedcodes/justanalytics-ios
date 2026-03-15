/// @file Transport.swift
/// @description HTTP batch transport with file-backed queue for the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// File-backed event queue with batched HTTP upload.
///
/// Events are persisted to disk immediately and flushed to the server
/// in batches. The transport is battery- and network-aware, reducing
/// flush frequency in low-power mode.
public final class Transport: @unchecked Sendable {
    /// The SDK options.
    private let options: JustAnalyticsOptions

    /// The directory for persisting queued events.
    private let queueDirectory: URL

    /// URLSession for uploading events (not instrumented to avoid recursion).
    private let session: URLSession

    /// Serial queue for file I/O and batching.
    private let workQueue = DispatchQueue(label: "com.justanalytics.transport", qos: .utility)

    /// Timer for periodic flushing.
    private var flushTimer: DispatchSourceTimer?

    /// Lock for thread-safe access.
    private let lock = NSLock()

    /// Whether the transport is currently flushing.
    private var isFlushing = false

    /// Debug logger.
    private let logger: Logger

    /// Creates a new transport.
    ///
    /// - Parameters:
    ///   - options: The SDK options.
    ///   - queueDirectory: Custom directory for event storage. Defaults to app's caches directory.
    ///   - session: Custom URLSession. Defaults to a non-instrumented ephemeral session.
    init(
        options: JustAnalyticsOptions,
        queueDirectory: URL? = nil,
        session: URLSession? = nil
    ) {
        self.options = options
        self.logger = Logger(enabled: options.debug, prefix: "[JA:Transport]")

        // Use a session with no protocol classes to avoid intercepting our own requests
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = []
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        self.session = session ?? URLSession(configuration: config)

        // Set up queue directory
        if let dir = queueDirectory {
            self.queueDirectory = dir
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            self.queueDirectory = caches.appendingPathComponent("com.justanalytics.queue", isDirectory: true)
        }

        // Create directory if needed
        try? FileManager.default.createDirectory(at: self.queueDirectory, withIntermediateDirectories: true)
    }

    /// Starts the periodic flush timer.
    func start() {
        let timer = DispatchSource.makeTimerSource(queue: workQueue)
        timer.schedule(
            deadline: .now() + options.flushInterval,
            repeating: options.flushInterval
        )
        timer.setEventHandler { [weak self] in
            self?.flush()
        }
        timer.resume()
        flushTimer = timer
        logger.log("Transport started with flush interval: \(options.flushInterval)s")
    }

    /// Stops the flush timer and performs a final flush.
    func stop() {
        flushTimer?.cancel()
        flushTimer = nil
        flush()
        logger.log("Transport stopped")
    }

    /// Enqueues an event for delivery.
    ///
    /// The event is immediately persisted to disk and will be sent in the next
    /// flush cycle or when the batch size threshold is reached.
    ///
    /// - Parameter envelope: The event to enqueue.
    func enqueue(_ envelope: EventEnvelope) {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.persistToDisk(envelope)
            self.enforceQueueLimit()

            // Check if we should flush immediately
            let count = self.pendingEventCount()
            if count >= self.options.maxBatchSize {
                self.logger.log("Batch size reached (\(count)), flushing")
                self.flush()
            }
        }
    }

    /// Flushes all pending events to the server.
    func flush() {
        workQueue.async { [weak self] in
            self?.performFlush()
        }
    }

    /// Synchronous flush implementation (must be called on workQueue).
    private func performFlush() {
        lock.lock()
        guard !isFlushing else {
            lock.unlock()
            return
        }
        isFlushing = true
        lock.unlock()

        defer {
            lock.lock()
            isFlushing = false
            lock.unlock()
        }

        // Check battery/power mode
        #if canImport(UIKit) && !targetEnvironment(macCatalyst)
        if options.respectLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled {
            logger.log("Low power mode active, skipping flush")
            return
        }
        #endif

        let events = loadFromDisk()
        guard !events.isEmpty else {
            logger.log("No pending events to flush")
            return
        }

        logger.log("Flushing \(events.count) events")

        // Group events by type
        let errors = events.filter { $0.event.type == .error }
        let spans = events.filter { $0.event.type == .span }
        let logs = events.filter { $0.event.type == .log }

        // Send each group to its endpoint
        let group = DispatchGroup()

        if !errors.isEmpty {
            group.enter()
            send(events: errors.map(\.event), endpoint: "/api/ingest/errors") { [weak self] success in
                if success {
                    self?.removeFiles(errors.map(\.fileURL))
                }
                group.leave()
            }
        }

        if !spans.isEmpty {
            group.enter()
            send(events: spans.map(\.event), endpoint: "/api/ingest/spans") { [weak self] success in
                if success {
                    self?.removeFiles(spans.map(\.fileURL))
                }
                group.leave()
            }
        }

        if !logs.isEmpty {
            group.enter()
            send(events: logs.map(\.event), endpoint: "/api/ingest/logs") { [weak self] success in
                if success {
                    self?.removeFiles(logs.map(\.fileURL))
                }
                group.leave()
            }
        }

        group.wait()
    }

    /// Sends a batch of events to the given endpoint.
    private func send(
        events: [EventEnvelope],
        endpoint: String,
        completion: @escaping (Bool) -> Void
    ) {
        guard let url = URL(string: endpoint, relativeTo: options.apiURL) else {
            logger.log("Invalid endpoint URL: \(endpoint)")
            completion(false)
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(options.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(options.siteId, forHTTPHeaderField: "X-Site-ID")
        request.setValue("justanalytics-ios/\(justAnalyticsSDKVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            request.httpBody = try encoder.encode(events)
        } catch {
            logger.log("Failed to encode events: \(error)")
            completion(false)
            return
        }

        let task = session.dataTask(with: request) { [weak self] _, response, error in
            if let error = error {
                self?.logger.log("Upload failed: \(error.localizedDescription)")
                completion(false)
                return
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                self?.logger.log("Upload failed: no HTTP response")
                completion(false)
                return
            }

            let success = (200...299).contains(httpResponse.statusCode)
            if success {
                self?.logger.log("Upload succeeded (\(events.count) events to \(endpoint))")
            } else {
                self?.logger.log("Upload failed with status \(httpResponse.statusCode)")
            }
            completion(success)
        }
        task.resume()
    }

    // MARK: - File Persistence

    /// Persists an event envelope to disk as a JSON file.
    private func persistToDisk(_ envelope: EventEnvelope) {
        let fileName = "\(envelope.type.rawValue)_\(envelope.spanId)_\(Int(Date().timeIntervalSince1970 * 1000)).json"
        let fileURL = queueDirectory.appendingPathComponent(fileName)

        do {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            let data = try encoder.encode(envelope)
            try data.write(to: fileURL, options: .atomic)
            logger.log("Persisted event to \(fileName)")
        } catch {
            logger.log("Failed to persist event: \(error)")
        }
    }

    /// A persisted event with its file URL for later deletion.
    private struct PersistedEvent {
        let event: EventEnvelope
        let fileURL: URL
    }

    /// Loads all persisted events from disk.
    private func loadFromDisk() -> [PersistedEvent] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: queueDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: .skipsHiddenFiles
        ) else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        return files
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { fileURL -> PersistedEvent? in
                guard let data = try? Data(contentsOf: fileURL),
                      let event = try? decoder.decode(EventEnvelope.self, from: data) else {
                    // Remove corrupt files
                    try? fm.removeItem(at: fileURL)
                    return nil
                }
                return PersistedEvent(event: event, fileURL: fileURL)
            }
    }

    /// Removes files after successful upload.
    private func removeFiles(_ urls: [URL]) {
        let fm = FileManager.default
        for url in urls {
            try? fm.removeItem(at: url)
        }
    }

    /// Enforces the maximum queue size by removing oldest events.
    private func enforceQueueLimit() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: queueDirectory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return }

        let jsonFiles = files.filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        if jsonFiles.count > options.maxQueueSize {
            let excess = jsonFiles.count - options.maxQueueSize
            for i in 0..<excess {
                try? fm.removeItem(at: jsonFiles[i])
            }
            logger.log("Dropped \(excess) oldest events (queue limit: \(options.maxQueueSize))")
        }
    }

    /// Returns the count of pending event files.
    func pendingEventCount() -> Int {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: queueDirectory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return 0 }
        return files.filter { $0.pathExtension == "json" }.count
    }

    /// Removes all pending events from disk.
    func clearQueue() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: queueDirectory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        ) else { return }
        for file in files where file.pathExtension == "json" {
            try? fm.removeItem(at: file)
        }
        logger.log("Queue cleared")
    }
}

// MARK: - Internal Logger

/// Simple debug logger for SDK internals.
struct Logger {
    let enabled: Bool
    let prefix: String

    func log(_ message: String) {
        guard enabled else { return }
        print("\(prefix) \(message)")
    }
}
