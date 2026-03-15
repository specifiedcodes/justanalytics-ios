/// @file Client.swift
/// @description Core Client class for the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// The core client that manages SDK lifecycle, event capture, and transport.
///
/// The `Client` is the internal engine behind the `JustAnalytics` public facade.
/// It handles initialization, event queuing, user context, and coordinates
/// all auto-instrumentation subsystems.
public final class Client: @unchecked Sendable {
    /// The SDK options.
    public let options: JustAnalyticsOptions

    /// The HTTP transport for sending events.
    let transport: Transport

    /// The current user (thread-safe access via lock).
    private var _user: JustAnalyticsUser?
    private let userLock = NSLock()

    /// Global tags applied to all events.
    private var _tags: [String: String] = [:]
    private let tagsLock = NSLock()

    /// The current active trace context for propagation.
    private var _currentTraceContext: TraceContext?
    private let traceContextLock = NSLock()

    /// The crash report store.
    private var crashReportStore: CrashReportStore?

    /// Debug logger.
    private let logger: Logger

    /// Whether the client has been started.
    private(set) var isStarted = false

    /// Creates a new client.
    ///
    /// - Parameters:
    ///   - options: The SDK configuration options.
    ///   - transport: Optional custom transport (for testing).
    public init(options: JustAnalyticsOptions, transport: Transport? = nil) {
        self.options = options
        self.logger = Logger(enabled: options.debug, prefix: "[JA:Client]")
        self.transport = transport ?? Transport(options: options)
    }

    /// Starts the client and all enabled subsystems.
    func start() {
        guard !isStarted else {
            logger.log("Client already started")
            return
        }
        isStarted = true

        // Start transport
        transport.start()

        // Send any persisted crash reports from previous session
        if options.enableCrashReporting {
            crashReportStore = CrashReportStore(options: options, logger: logger)
            sendPersistedCrashReports()
            installCrashHandlers()
        }

        // Install auto-instrumentation
        #if canImport(UIKit) && !targetEnvironment(macCatalyst)
        if options.enableAutoScreenTracking {
            ViewControllerTracking.install(client: self)
        }

        if options.enableAppStartTracking {
            AppStartTracker.shared.captureAppStart(client: self)
        }

        AppLifecycleTracker.install(client: self)
        #endif

        if options.enableNetworkInstrumentation {
            URLSessionInstrumentation.install(client: self)
        }

        logger.log("Client started (siteId: \(options.siteId), env: \(options.environment))")
    }

    /// Stops the client and all subsystems.
    func stop() {
        guard isStarted else { return }
        isStarted = false

        transport.stop()

        #if canImport(UIKit) && !targetEnvironment(macCatalyst)
        AppLifecycleTracker.uninstall()
        #endif

        if options.enableNetworkInstrumentation {
            URLSessionInstrumentation.uninstall()
        }

        logger.log("Client stopped")
    }

    // MARK: - User Context

    /// The current user.
    public var user: JustAnalyticsUser? {
        get {
            userLock.lock()
            defer { userLock.unlock() }
            return _user
        }
        set {
            userLock.lock()
            defer { userLock.unlock() }
            _user = newValue
            logger.log("User set: \(newValue?.id ?? "nil")")
        }
    }

    /// Returns the current user as a `UserPayload` for serialization.
    var userPayload: UserPayload? {
        user?.toPayload()
    }

    // MARK: - Tags

    /// Sets a global tag applied to all subsequent events.
    ///
    /// - Parameters:
    ///   - key: The tag key.
    ///   - value: The tag value.
    public func setTag(key: String, value: String) {
        tagsLock.lock()
        defer { tagsLock.unlock() }
        _tags[key] = value
    }

    /// Removes a global tag.
    ///
    /// - Parameter key: The tag key to remove.
    public func removeTag(key: String) {
        tagsLock.lock()
        defer { tagsLock.unlock() }
        _tags.removeValue(forKey: key)
    }

    /// Returns a copy of the current global tags merged with provided tags.
    func mergedTags(with extra: [String: String]? = nil) -> [String: String] {
        tagsLock.lock()
        let base = _tags
        tagsLock.unlock()
        guard let extra = extra else { return base }
        return base.merging(extra) { _, new in new }
    }

    // MARK: - Trace Context

    /// The current active trace context.
    public var currentTraceContext: TraceContext? {
        get {
            traceContextLock.lock()
            defer { traceContextLock.unlock() }
            return _currentTraceContext
        }
        set {
            traceContextLock.lock()
            defer { traceContextLock.unlock() }
            _currentTraceContext = newValue
        }
    }

    // MARK: - Capture Methods

    /// Captures an error/exception event.
    ///
    /// - Parameters:
    ///   - error: The error to capture.
    ///   - tags: Additional tags.
    ///   - extra: Additional context data.
    public func captureException(_ error: Error, tags: [String: String]? = nil, extra: [String: Any]? = nil) {
        let nsError = error as NSError
        let errorType = String(describing: type(of: error))
        let message = error.localizedDescription

        // Get stack trace
        let stacktrace = Thread.callStackSymbols.joined(separator: "\n")

        let envelope = EventEnvelope(
            type: .error,
            operation: "exception",
            description: message,
            status: SpanStatus.error.rawValue,
            environment: options.environment,
            release: options.release,
            tags: mergedTags(with: tags),
            data: extra.map { wrapExtra($0) },
            user: userPayload,
            error: ErrorPayload(
                type: errorType,
                message: "\(nsError.domain)(\(nsError.code)): \(message)",
                stacktrace: stacktrace
            )
        )

        transport.enqueue(envelope)
        logger.log("Captured exception: \(errorType) - \(message)")
    }

    /// Captures a message/log event.
    ///
    /// - Parameters:
    ///   - message: The message to capture.
    ///   - level: The log level.
    public func captureMessage(_ message: String, level: JustAnalyticsLevel) {
        let envelope = EventEnvelope(
            type: .log,
            operation: "log.\(level.rawValue)",
            description: message,
            environment: options.environment,
            release: options.release,
            tags: mergedTags(),
            user: userPayload,
            level: level.rawValue,
            message: message
        )

        transport.enqueue(envelope)
        logger.log("Captured message [\(level.rawValue)]: \(message)")
    }

    /// Tracks a custom event.
    ///
    /// - Parameters:
    ///   - event: The event name (e.g., "button_tap", "purchase_complete").
    ///   - properties: Additional properties for this event.
    public func trackEvent(_ event: String, properties: [String: Any]? = nil) {
        let envelope = EventEnvelope(
            type: .span,
            operation: "custom.event",
            description: event,
            durationMs: 0,
            status: SpanStatus.ok.rawValue,
            environment: options.environment,
            release: options.release,
            tags: mergedTags(),
            data: properties.map { wrapExtra($0) },
            user: userPayload
        )

        transport.enqueue(envelope)
        logger.log("Tracked event: \(event)")
    }

    /// Enqueues a finished span for delivery.
    ///
    /// - Parameter span: The finished span.
    func captureSpan(_ span: Span) {
        guard span.isFinished else {
            logger.log("Attempted to capture unfinished span: \(span.operation)")
            return
        }

        let envelope = span.toEnvelope(
            environment: options.environment,
            release: options.release,
            userPayload: userPayload
        )
        transport.enqueue(envelope)
        logger.log("Captured span: \(span.operation) (\(span.durationMs ?? 0)ms)")
    }

    /// Creates a new span and registers it for capture on finish.
    ///
    /// - Parameters:
    ///   - operation: The operation name.
    ///   - description: A description for the span.
    /// - Returns: A new `Span` that will be captured when finished.
    public func startSpan(operation: String, description: String? = nil) -> Span {
        let context: TraceContext
        let parentId: String?

        if let current = currentTraceContext {
            context = TraceContext(traceId: current.traceId)
            parentId = current.spanId
        } else {
            context = TraceContext()
            parentId = nil
        }

        return Span(
            operation: operation,
            description: description,
            traceContext: context,
            parentSpanId: parentId
        ) { [weak self] finishedSpan in
            self?.captureSpan(finishedSpan)
        }
    }

    // MARK: - Crash Reporting

    /// Installs POSIX signal handlers and NSException handler.
    private func installCrashHandlers() {
        guard let store = crashReportStore else { return }
        SignalHandler.install(store: store, options: options, userPayload: userPayload)
        ExceptionHandler.install(store: store, options: options, userPayload: userPayload)
        logger.log("Crash handlers installed")
    }

    /// Sends any crash reports persisted from a previous session.
    private func sendPersistedCrashReports() {
        guard let store = crashReportStore else { return }
        let reports = store.loadReports()
        guard !reports.isEmpty else { return }

        logger.log("Sending \(reports.count) persisted crash reports")
        for report in reports {
            transport.enqueue(report)
        }
        store.clearReports()
    }
}
