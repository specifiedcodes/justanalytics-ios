/// @file AppLifecycleTracker.swift
/// @description UIApplication lifecycle tracking via notification observers.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Observes `UIApplication` notifications for foreground/background/terminate
/// transitions and triggers event flush on background/terminate.

#if canImport(UIKit) && !targetEnvironment(macCatalyst)
import UIKit

/// Tracks app lifecycle transitions and triggers flushes at appropriate times.
///
/// Listens for:
/// - `willEnterForeground` — resumes flush timer
/// - `didEnterBackground` — flushes pending events
/// - `willTerminate` — performs final flush
public enum AppLifecycleTracker {
    /// Whether the tracker is installed.
    private(set) static var isInstalled = false

    /// Weak reference to the client.
    private static weak var client: Client?

    /// The observer tokens for removal.
    private static var observers: [NSObjectProtocol] = []

    /// Installs lifecycle observers.
    ///
    /// - Parameter client: The JustAnalytics client.
    static func install(client: Client) {
        guard !isInstalled else { return }
        isInstalled = true
        self.client = client

        let center = NotificationCenter.default

        // App entering foreground
        let foregroundObserver = center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            handleWillEnterForeground()
        }

        // App entering background
        let backgroundObserver = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            handleDidEnterBackground()
        }

        // App terminating
        let terminateObserver = center.addObserver(
            forName: UIApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { _ in
            handleWillTerminate()
        }

        // App did become active
        let activeObserver = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            handleDidBecomeActive()
        }

        observers = [foregroundObserver, backgroundObserver, terminateObserver, activeObserver]
    }

    /// Removes lifecycle observers.
    static func uninstall() {
        guard isInstalled else { return }
        isInstalled = false

        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
        client = nil
    }

    // MARK: - Handlers

    private static func handleWillEnterForeground() {
        guard let client = client else { return }

        // Track lifecycle event
        let envelope = EventEnvelope(
            type: .span,
            operation: "app.lifecycle",
            description: "App entered foreground",
            durationMs: 0,
            status: SpanStatus.ok.rawValue,
            environment: client.options.environment,
            release: client.options.release,
            tags: client.mergedTags(with: ["lifecycle.event": "foreground"]),
            user: client.userPayload
        )
        client.transport.enqueue(envelope)

        // Restart transport timer
        client.transport.start()
    }

    private static func handleDidEnterBackground() {
        guard let client = client else { return }

        // Track lifecycle event
        let envelope = EventEnvelope(
            type: .span,
            operation: "app.lifecycle",
            description: "App entered background",
            durationMs: 0,
            status: SpanStatus.ok.rawValue,
            environment: client.options.environment,
            release: client.options.release,
            tags: client.mergedTags(with: ["lifecycle.event": "background"]),
            user: client.userPayload
        )
        client.transport.enqueue(envelope)

        // Flush all pending events before backgrounding
        client.transport.flush()
    }

    private static func handleWillTerminate() {
        guard let client = client else { return }

        // Track lifecycle event
        let envelope = EventEnvelope(
            type: .span,
            operation: "app.lifecycle",
            description: "App will terminate",
            durationMs: 0,
            status: SpanStatus.ok.rawValue,
            environment: client.options.environment,
            release: client.options.release,
            tags: client.mergedTags(with: ["lifecycle.event": "terminate"]),
            user: client.userPayload
        )
        client.transport.enqueue(envelope)

        // Final flush
        client.transport.flush()
    }

    private static func handleDidBecomeActive() {
        guard let client = client else { return }

        let envelope = EventEnvelope(
            type: .span,
            operation: "app.lifecycle",
            description: "App became active",
            durationMs: 0,
            status: SpanStatus.ok.rawValue,
            environment: client.options.environment,
            release: client.options.release,
            tags: client.mergedTags(with: ["lifecycle.event": "active"]),
            user: client.userPayload
        )
        client.transport.enqueue(envelope)
    }
}
#endif
