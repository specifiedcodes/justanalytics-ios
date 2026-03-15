/// @file Options.swift
/// @description Configuration options for the JustAnalytics SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation

/// Configuration options for initializing the JustAnalytics SDK.
///
/// Example:
/// ```swift
/// let options = JustAnalyticsOptions(
///     siteId: "site_abc123",
///     apiKey: "ja_sk_...",
///     environment: "production",
///     release: "1.0.0"
/// )
/// JustAnalytics.start(options: options)
/// ```
public struct JustAnalyticsOptions: Sendable {
    /// The site identifier from your JustAnalytics dashboard.
    public let siteId: String

    /// The API key for authenticating with JustAnalytics ingestion endpoints.
    /// Must start with `ja_sk_`.
    public let apiKey: String

    /// The environment name (e.g., "production", "staging", "development").
    public let environment: String

    /// The release/version string for this app build (e.g., "1.0.0+42").
    public let release: String

    /// The base URL for the JustAnalytics API. Defaults to `https://justanalytics.app`.
    public let apiURL: URL

    /// Maximum number of events to batch before flushing. Defaults to 20.
    public let maxBatchSize: Int

    /// Interval in seconds between automatic flushes. Defaults to 30.
    public let flushInterval: TimeInterval

    /// Whether to enable automatic crash reporting. Defaults to `true`.
    public let enableCrashReporting: Bool

    /// Whether to enable automatic network instrumentation. Defaults to `true`.
    public let enableNetworkInstrumentation: Bool

    /// Whether to enable automatic screen tracking via UIViewController swizzling. Defaults to `true`.
    public let enableAutoScreenTracking: Bool

    /// Whether to enable app start performance measurement. Defaults to `true`.
    public let enableAppStartTracking: Bool

    /// Whether to respect low-power mode and reduce flush frequency. Defaults to `true`.
    public let respectLowPowerMode: Bool

    /// Maximum number of events to store on disk before dropping oldest. Defaults to 1000.
    public let maxQueueSize: Int

    /// Enable debug logging to console. Defaults to `false`.
    public let debug: Bool

    /// Creates a new options instance.
    ///
    /// - Parameters:
    ///   - siteId: The site identifier from your dashboard.
    ///   - apiKey: The API key (must start with `ja_sk_`).
    ///   - environment: The environment name.
    ///   - release: The release/version string.
    ///   - apiURL: The base API URL. Defaults to `https://justanalytics.app`.
    ///   - maxBatchSize: Maximum batch size before flush. Defaults to 20.
    ///   - flushInterval: Seconds between flushes. Defaults to 30.
    ///   - enableCrashReporting: Enable crash reporting. Defaults to `true`.
    ///   - enableNetworkInstrumentation: Enable network instrumentation. Defaults to `true`.
    ///   - enableAutoScreenTracking: Enable auto screen tracking. Defaults to `true`.
    ///   - enableAppStartTracking: Enable app start tracking. Defaults to `true`.
    ///   - respectLowPowerMode: Respect low-power mode. Defaults to `true`.
    ///   - maxQueueSize: Max disk queue size. Defaults to 1000.
    ///   - debug: Enable debug logging. Defaults to `false`.
    public init(
        siteId: String,
        apiKey: String,
        environment: String = "production",
        release: String = "1.0.0",
        apiURL: URL = URL(string: "https://justanalytics.app")!,
        maxBatchSize: Int = 20,
        flushInterval: TimeInterval = 30,
        enableCrashReporting: Bool = true,
        enableNetworkInstrumentation: Bool = true,
        enableAutoScreenTracking: Bool = true,
        enableAppStartTracking: Bool = true,
        respectLowPowerMode: Bool = true,
        maxQueueSize: Int = 1000,
        debug: Bool = false
    ) {
        self.siteId = siteId
        self.apiKey = apiKey
        self.environment = environment
        self.release = release
        self.apiURL = apiURL
        self.maxBatchSize = max(1, maxBatchSize)
        self.flushInterval = max(1, flushInterval)
        self.enableCrashReporting = enableCrashReporting
        self.enableNetworkInstrumentation = enableNetworkInstrumentation
        self.enableAutoScreenTracking = enableAutoScreenTracking
        self.enableAppStartTracking = enableAppStartTracking
        self.respectLowPowerMode = respectLowPowerMode
        self.maxQueueSize = max(10, maxQueueSize)
        self.debug = debug
    }
}
