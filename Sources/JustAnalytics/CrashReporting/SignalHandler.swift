/// @file SignalHandler.swift
/// @description POSIX signal handlers for crash reporting.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Installs signal handlers for `SIGABRT`, `SIGSEGV`, `SIGBUS`, `SIGFPE`,
/// `SIGILL`, and `SIGTRAP` to capture fatal crashes.

import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// POSIX signal handler installer for crash detection.
///
/// When a fatal signal is received, the handler captures the stack trace,
/// persists it to disk via `CrashReportStore`, and then re-raises the signal
/// so the default handler can terminate the process normally.
public enum SignalHandler {
    /// The signals we handle.
    static let handledSignals: [Int32] = [
        SIGABRT,
        SIGSEGV,
        SIGBUS,
        SIGFPE,
        SIGILL,
        SIGTRAP
    ]

    /// Previous signal actions to restore after handling.
    private static var previousActions: [Int32: sigaction] = [:]

    /// Shared crash report store (set during install).
    fileprivate static var store: CrashReportStore?

    /// SDK options for environment/release info.
    fileprivate static var sdkOptions: JustAnalyticsOptions?

    /// User payload at time of install (snapshot).
    fileprivate static var userPayloadSnapshot: UserPayload?

    /// Whether signal handlers have been installed.
    private(set) static var isInstalled = false

    /// Installs signal handlers for all crash signals.
    ///
    /// - Parameters:
    ///   - store: The crash report store for persisting reports.
    ///   - options: The SDK options.
    ///   - userPayload: The current user payload (snapshot at install time).
    static func install(store: CrashReportStore, options: JustAnalyticsOptions, userPayload: UserPayload?) {
        guard !isInstalled else { return }
        isInstalled = true

        self.store = store
        self.sdkOptions = options
        self.userPayloadSnapshot = userPayload

        for signal in handledSignals {
            var action = sigaction()
            #if arch(x86_64) || arch(arm64)
            action.__sigaction_u.__sa_handler = signalHandlerCallback
            #else
            action.__sigaction_u.__sa_handler = signalHandlerCallback
            #endif
            sigemptyset(&action.sa_mask)
            action.sa_flags = 0

            var previousAction = sigaction()
            if sigaction(signal, &action, &previousAction) == 0 {
                previousActions[signal] = previousAction
            }
        }
    }

    /// Uninstalls signal handlers and restores previous actions.
    static func uninstall() {
        guard isInstalled else { return }
        isInstalled = false

        for (signal, var previousAction) in previousActions {
            sigaction(signal, &previousAction, nil)
        }
        previousActions.removeAll()
        store = nil
        sdkOptions = nil
        userPayloadSnapshot = nil
    }

    /// Returns a human-readable name for a signal number.
    ///
    /// - Parameter signal: The POSIX signal number.
    /// - Returns: The signal name (e.g., "SIGSEGV").
    static func signalName(_ signal: Int32) -> String {
        switch signal {
        case SIGABRT: return "SIGABRT"
        case SIGSEGV: return "SIGSEGV"
        case SIGBUS:  return "SIGBUS"
        case SIGFPE:  return "SIGFPE"
        case SIGILL:  return "SIGILL"
        case SIGTRAP: return "SIGTRAP"
        default:      return "SIGNAL(\(signal))"
        }
    }
}

/// The C-level signal handler callback.
///
/// This function runs in signal context, so it must avoid:
/// - Memory allocation (malloc)
/// - Objective-C messaging
/// - Most Foundation APIs
///
/// We do our best by writing pre-encoded data to disk synchronously.
private func signalHandlerCallback(_ sig: Int32) {
    let name = SignalHandler.signalName(sig)
    let symbols = Thread.callStackSymbols

    // Persist crash report (best effort in signal context)
    if let store = SignalHandler.store,
       let options = SignalHandler.sdkOptions {
        store.persistCrashSignal(
            signalName: name,
            signalCode: sig,
            stackSymbols: symbols,
            options: options,
            userPayload: SignalHandler.userPayloadSnapshot
        )
    }

    // Restore default handler and re-raise
    signal(sig, SIG_DFL)
    raise(sig)
}
