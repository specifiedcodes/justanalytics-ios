/// @file SignalHandlerTests.swift
/// @description Tests for SignalHandler.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class SignalHandlerTests: XCTestCase {
    private var tempDir: URL!
    private var store: CrashReportStore!
    private var options: JustAnalyticsOptions!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ja-signal-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            environment: "test",
            release: "1.0.0",
            enableCrashReporting: true,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        store = CrashReportStore(options: options, directory: tempDir)
    }

    override func tearDown() {
        SignalHandler.uninstall()
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - Installation

    func testInstallSetsIsInstalled() {
        SignalHandler.install(store: store, options: options, userPayload: nil)
        XCTAssertTrue(SignalHandler.isInstalled)
    }

    func testInstallIsIdempotent() {
        SignalHandler.install(store: store, options: options, userPayload: nil)
        SignalHandler.install(store: store, options: options, userPayload: nil)
        XCTAssertTrue(SignalHandler.isInstalled)
    }

    func testUninstall() {
        SignalHandler.install(store: store, options: options, userPayload: nil)
        SignalHandler.uninstall()
        XCTAssertFalse(SignalHandler.isInstalled)
    }

    // MARK: - Signal Names

    func testSignalNameMapping() {
        XCTAssertEqual(SignalHandler.signalName(SIGABRT), "SIGABRT")
        XCTAssertEqual(SignalHandler.signalName(SIGSEGV), "SIGSEGV")
        XCTAssertEqual(SignalHandler.signalName(SIGBUS), "SIGBUS")
        XCTAssertEqual(SignalHandler.signalName(SIGFPE), "SIGFPE")
        XCTAssertEqual(SignalHandler.signalName(SIGILL), "SIGILL")
        XCTAssertEqual(SignalHandler.signalName(SIGTRAP), "SIGTRAP")
        XCTAssertEqual(SignalHandler.signalName(999), "SIGNAL(999)")
    }

    // MARK: - Handled Signals

    func testHandledSignalsList() {
        let expected: Set<Int32> = [SIGABRT, SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP]
        let actual = Set(SignalHandler.handledSignals)
        XCTAssertEqual(actual, expected)
    }

    // MARK: - Crash Report Persistence via Store

    func testCrashReportPersistedToStore() {
        store.persistCrashSignal(
            signalName: "SIGSEGV",
            signalCode: 11,
            stackSymbols: ["frame1", "frame2", "frame3"],
            options: options,
            userPayload: UserPayload(id: "u1")
        )

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports.first?.error?.type, "Signal")
        XCTAssertTrue(reports.first?.error?.message.contains("SIGSEGV") ?? false)
        XCTAssertTrue(reports.first?.error?.stacktrace?.contains("frame1") ?? false)
    }
}
