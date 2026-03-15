/// @file ExceptionHandler.swift
/// @description NSException handler for crash reporting.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Installs an uncaught exception handler via `NSSetUncaughtExceptionHandler`
/// to capture ObjC exceptions that would otherwise crash the app.

import Foundation

/// The previous exception handler, stored at file scope for C function access.
private var _previousHandler: (@convention(c) (NSException) -> Void)?

/// File-scope crash report store for C function access.
private var _exceptionStore: CrashReportStore?

/// File-scope SDK options for C function access.
private var _exceptionOptions: JustAnalyticsOptions?

/// File-scope user payload for C function access.
private var _exceptionUserPayload: UserPayload?

/// The C-compatible exception handler function.
private func jaExceptionHandler(_ exception: NSException) {
    let name = exception.name.rawValue
    let reason = exception.reason
    let symbols = exception.callStackSymbols

    // Persist crash report
    if let store = _exceptionStore, let options = _exceptionOptions {
        store.persistException(
            name: name,
            reason: reason,
            callStackSymbols: symbols,
            options: options,
            userPayload: _exceptionUserPayload
        )
    }

    // Chain to previous handler
    _previousHandler?(exception)
}

/// NSException handler for capturing uncaught Objective-C exceptions.
///
/// Works alongside `SignalHandler` to provide comprehensive crash reporting.
/// NSExceptions provide richer information (name, reason, userInfo) than signals.
public enum ExceptionHandler {
    /// Whether the handler has been installed.
    private(set) static var isInstalled = false

    /// Installs the uncaught exception handler.
    ///
    /// - Parameters:
    ///   - store: The crash report store.
    ///   - options: The SDK options.
    ///   - userPayload: The current user payload (snapshot).
    static func install(store: CrashReportStore, options: JustAnalyticsOptions, userPayload: UserPayload?) {
        guard !isInstalled else { return }
        isInstalled = true

        _exceptionStore = store
        _exceptionOptions = options
        _exceptionUserPayload = userPayload

        // Save previous handler for chaining
        _previousHandler = NSGetUncaughtExceptionHandler()

        NSSetUncaughtExceptionHandler(jaExceptionHandler)
    }

    /// Uninstalls the exception handler.
    static func uninstall() {
        guard isInstalled else { return }
        isInstalled = false

        // Restore previous handler or clear
        if let handler = _previousHandler {
            NSSetUncaughtExceptionHandler(handler)
        } else {
            NSSetUncaughtExceptionHandler(nil)
        }
        _previousHandler = nil
        _exceptionStore = nil
        _exceptionOptions = nil
        _exceptionUserPayload = nil
    }
}
