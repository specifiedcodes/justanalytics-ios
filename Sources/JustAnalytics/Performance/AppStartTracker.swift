/// @file AppStartTracker.swift
/// @description Measures app launch time for performance tracking.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Captures the time from process start to when the first meaningful
/// screen appears, reported as an `app.start` span.

import Foundation

/// Tracks app startup performance.
///
/// Measures two phases:
/// - **Cold start**: From process creation to first `viewDidAppear`
/// - **Runtime init**: From SDK `start()` call to first screen render
///
/// The process start time is obtained from the kernel via `ProcessInfo`.
public final class AppStartTracker: @unchecked Sendable {
    /// Shared singleton.
    public static let shared = AppStartTracker()

    /// The time when the SDK was started.
    private var sdkStartTime: Date?

    /// Whether app start has already been captured (only capture once).
    private var hasCaptured = false

    /// Lock for thread safety.
    private let lock = NSLock()

    private init() {}

    /// Records the SDK start time. Called from `Client.start()`.
    ///
    /// - Parameter client: The JustAnalytics client.
    func captureAppStart(client: Client) {
        lock.lock()
        guard !hasCaptured else {
            lock.unlock()
            return
        }
        hasCaptured = true
        lock.unlock()

        let sdkStart = Date()
        let processStart = Self.processStartTime()

        // Calculate cold start duration
        let coldStartMs = sdkStart.timeIntervalSince(processStart) * 1000

        // Create app start span
        let span = Span(
            operation: "app.start",
            description: "App cold start",
            startTime: processStart
        ) { finishedSpan in
            client.captureSpan(finishedSpan)
        }

        span.setTag(key: "app.start.type", value: "cold")
        span.setData(key: "app.start.duration_ms", value: coldStartMs)
        span.setData(key: "process.start_time", value: ISO8601DateFormatter.justAnalytics.string(from: processStart))

        // Add device info
        #if canImport(UIKit)
        #if !targetEnvironment(macCatalyst)
        span.setTag(key: "device.model", value: deviceModel())
        span.setTag(key: "os.version", value: UIDevice.current.systemVersion)
        span.setTag(key: "os.name", value: UIDevice.current.systemName)
        #endif
        #endif

        span.finish(status: .ok)
    }

    /// Returns the process start time from kernel info.
    ///
    /// Uses `sysctl` to get the process creation timestamp.
    ///
    /// - Returns: The `Date` when the process was created.
    static func processStartTime() -> Date {
        var kinfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]

        guard sysctl(&mib, UInt32(mib.count), &kinfo, &size, nil, 0) == 0 else {
            return Date()
        }

        let startTime = kinfo.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(startTime.tv_sec) + Double(startTime.tv_usec) / 1_000_000)
    }

    /// Returns the device model identifier (e.g., "iPhone14,2").
    private func deviceModel() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(validatingUTF8: $0) ?? "Unknown"
            }
        }
    }

    /// Resets the tracker (for testing).
    func reset() {
        lock.lock()
        hasCaptured = false
        sdkStartTime = nil
        lock.unlock()
    }
}
