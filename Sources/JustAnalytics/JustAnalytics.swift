/// @file JustAnalytics.swift
/// @description Public API facade for the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK
///
/// This is the main entry point for the SDK. All public methods are
/// static and route through to the underlying `Client` instance.
///
/// ## Quick Start
///
/// ```swift
/// import JustAnalytics
///
/// // Initialize in AppDelegate or @main App
/// JustAnalytics.start(options: JustAnalyticsOptions(
///     siteId: "site_abc123",
///     apiKey: "ja_sk_your_api_key",
///     environment: "production",
///     release: "1.0.0"
/// ))
///
/// // Set user context
/// JustAnalytics.setUser(JustAnalyticsUser(id: "user_42", email: "alice@example.com"))
///
/// // Track custom events
/// JustAnalytics.track(event: "purchase_complete", properties: ["amount": 99.99])
///
/// // Capture errors
/// do {
///     try riskyOperation()
/// } catch {
///     JustAnalytics.capture(exception: error, tags: ["module": "payment"])
/// }
///
/// // Log messages
/// JustAnalytics.capture(message: "User entered checkout", level: .info)
/// ```

import Foundation

/// The public API facade for JustAnalytics iOS SDK.
///
/// All methods are static. Initialize once with `start(options:)` at app launch.
public enum JustAnalytics {
    /// The underlying client instance. `nil` until `start(options:)` is called.
    private(set) static var client: Client?

    /// Internal lock for thread-safe client access.
    private static let lock = NSLock()

    // MARK: - Lifecycle

    /// Initializes and starts the JustAnalytics SDK.
    ///
    /// Call this once, typically in `application(_:didFinishLaunchingWithOptions:)` or
    /// your SwiftUI `App.init()`.
    ///
    /// - Parameter options: Configuration options for the SDK.
    public static func start(options: JustAnalyticsOptions) {
        lock.lock()
        defer { lock.unlock() }

        guard client == nil else {
            debugLog("SDK already started. Call stop() first to re-initialize.")
            return
        }

        let newClient = Client(options: options)
        client = newClient
        newClient.start()
    }

    /// Stops the SDK and flushes all pending events.
    ///
    /// After calling `stop()`, you may call `start(options:)` again to re-initialize.
    public static func stop() {
        lock.lock()
        defer { lock.unlock() }

        client?.stop()
        client = nil
    }

    /// Whether the SDK has been started.
    public static var isStarted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return client != nil
    }

    // MARK: - Error Capture

    /// Captures an exception/error event.
    ///
    /// - Parameters:
    ///   - exception: The error to capture.
    ///   - tags: Additional tags to attach to this event.
    ///   - extra: Additional context data.
    ///
    /// Example:
    /// ```swift
    /// do {
    ///     try riskyOperation()
    /// } catch {
    ///     JustAnalytics.capture(exception: error, tags: ["module": "auth"])
    /// }
    /// ```
    public static func capture(
        exception: Error,
        tags: [String: String] = [:],
        extra: [String: Any] = [:]
    ) {
        client?.captureException(exception, tags: tags.isEmpty ? nil : tags, extra: extra.isEmpty ? nil : extra)
    }

    /// Captures a log message.
    ///
    /// - Parameters:
    ///   - message: The message text.
    ///   - level: The log severity level.
    ///
    /// Example:
    /// ```swift
    /// JustAnalytics.capture(message: "User completed onboarding", level: .info)
    /// ```
    public static func capture(message: String, level: JustAnalyticsLevel) {
        client?.captureMessage(message, level: level)
    }

    // MARK: - Event Tracking

    /// Tracks a custom analytics event.
    ///
    /// - Parameters:
    ///   - event: The event name.
    ///   - properties: Additional properties to attach.
    ///
    /// Example:
    /// ```swift
    /// JustAnalytics.track(event: "add_to_cart", properties: [
    ///     "product_id": "SKU-123",
    ///     "price": 29.99
    /// ])
    /// ```
    public static func track(event: String, properties: [String: Any] = [:]) {
        client?.trackEvent(event, properties: properties.isEmpty ? nil : properties)
    }

    // MARK: - User Context

    /// Sets the current user for event attribution.
    ///
    /// - Parameter user: The user to associate with subsequent events.
    ///
    /// Example:
    /// ```swift
    /// JustAnalytics.setUser(JustAnalyticsUser(
    ///     id: "user_42",
    ///     email: "alice@example.com",
    ///     username: "alice"
    /// ))
    /// ```
    public static func setUser(_ user: JustAnalyticsUser) {
        client?.user = user
    }

    /// Clears the current user context.
    public static func clearUser() {
        client?.user = nil
    }

    // MARK: - Tags

    /// Sets a global tag that will be attached to all subsequent events.
    ///
    /// - Parameters:
    ///   - key: The tag key.
    ///   - value: The tag value.
    public static func setTag(key: String, value: String) {
        client?.setTag(key: key, value: value)
    }

    /// Removes a global tag.
    ///
    /// - Parameter key: The tag key to remove.
    public static func removeTag(key: String) {
        client?.removeTag(key: key)
    }

    // MARK: - Spans

    /// Starts a new trace span.
    ///
    /// - Parameters:
    ///   - operation: The operation name (e.g., "http.client", "db.query").
    ///   - description: A human-readable description.
    /// - Returns: A `Span` instance. Call `span.finish()` when done.
    ///
    /// Example:
    /// ```swift
    /// let span = JustAnalytics.startSpan(operation: "api.call", description: "Fetch user profile")
    /// // ... perform work ...
    /// span.finish(status: .ok)
    /// ```
    public static func startSpan(operation: String, description: String? = nil) -> Span? {
        client?.startSpan(operation: operation, description: description)
    }

    // MARK: - Flush

    /// Manually triggers a flush of all pending events.
    ///
    /// Events are automatically flushed on a timer and when batch size is reached.
    /// Use this for explicit flush before app termination or background transition.
    public static func flush() {
        client?.transport.flush()
    }

    // MARK: - Debug

    private static func debugLog(_ message: String) {
        if client?.options.debug ?? false {
            print("[JA] \(message)")
        }
    }
}
