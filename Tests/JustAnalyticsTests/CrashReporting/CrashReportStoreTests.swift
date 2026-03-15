/// @file CrashReportStoreTests.swift
/// @description Tests for CrashReportStore.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class CrashReportStoreTests: XCTestCase {
    private var tempDir: URL!
    private var store: CrashReportStore!
    private var options: JustAnalyticsOptions!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ja-crash-tests-\(UUID().uuidString)", isDirectory: true)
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
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - Initialization

    func testStoreCreatesDirectory() {
        let customDir = tempDir.appendingPathComponent("custom-crashes", isDirectory: true)
        _ = CrashReportStore(options: options, directory: customDir)
        XCTAssertTrue(FileManager.default.fileExists(atPath: customDir.path))
    }

    // MARK: - Persist and Load

    func testPersistAndLoadReport() {
        let envelope = EventEnvelope(
            type: .error,
            operation: "crash.signal",
            description: "SIGSEGV",
            status: SpanStatus.error.rawValue,
            environment: "test",
            release: "1.0.0",
            error: ErrorPayload(
                type: "Signal",
                message: "Received signal SIGSEGV",
                stacktrace: "frame0\nframe1\nframe2"
            )
        )

        store.persistReport(envelope)

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)

        let report = reports.first!
        XCTAssertEqual(report.type, .error)
        XCTAssertEqual(report.operation, "crash.signal")
        XCTAssertEqual(report.error?.type, "Signal")
        XCTAssertEqual(report.error?.message, "Received signal SIGSEGV")
        XCTAssertEqual(report.error?.stacktrace, "frame0\nframe1\nframe2")
        XCTAssertEqual(report.source, "mobile")
        XCTAssertEqual(report.platform, "ios")
    }

    func testPersistMultipleReports() {
        for i in 0..<5 {
            let envelope = EventEnvelope(
                type: .error,
                operation: "crash.signal",
                description: "Signal \(i)",
                environment: "test",
                release: "1.0.0"
            )
            store.persistReport(envelope)
            // Small delay so filenames differ
            Thread.sleep(forTimeInterval: 0.01)
        }

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 5)
    }

    // MARK: - Clear

    func testClearReports() {
        store.persistReport(EventEnvelope(
            type: .error,
            operation: "crash",
            environment: "test",
            release: "1.0.0"
        ))
        XCTAssertEqual(store.reportCount, 1)

        store.clearReports()
        XCTAssertEqual(store.reportCount, 0)
        XCTAssertTrue(store.loadReports().isEmpty)
    }

    // MARK: - Report Count

    func testReportCountStartsAtZero() {
        XCTAssertEqual(store.reportCount, 0)
    }

    func testReportCountAfterPersist() {
        store.persistReport(EventEnvelope(
            type: .error,
            operation: "crash",
            environment: "test",
            release: "1.0.0"
        ))
        XCTAssertEqual(store.reportCount, 1)
    }

    // MARK: - Signal Crash Report

    func testPersistCrashSignal() {
        store.persistCrashSignal(
            signalName: "SIGABRT",
            signalCode: 6,
            stackSymbols: ["0   libsystem_kernel.dylib", "1   libsystem_c.dylib", "2   MyApp"],
            options: options,
            userPayload: UserPayload(id: "user-42", email: "test@test.com")
        )

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)

        let report = reports.first!
        XCTAssertEqual(report.type, .error)
        XCTAssertEqual(report.operation, "crash.signal")
        XCTAssertEqual(report.error?.type, "Signal")
        XCTAssertTrue(report.error?.message.contains("SIGABRT") ?? false)
        XCTAssertTrue(report.error?.message.contains("6") ?? false)
        XCTAssertEqual(report.tags?["crash.signal"], "SIGABRT")
        XCTAssertEqual(report.tags?["crash.type"], "signal")
        XCTAssertEqual(report.user?.id, "user-42")
    }

    // MARK: - Exception Crash Report

    func testPersistException() {
        store.persistException(
            name: "NSInvalidArgumentException",
            reason: "Unrecognized selector sent to instance",
            callStackSymbols: ["frame0", "frame1"],
            options: options,
            userPayload: nil
        )

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)

        let report = reports.first!
        XCTAssertEqual(report.operation, "crash.exception")
        XCTAssertEqual(report.error?.type, "NSInvalidArgumentException")
        XCTAssertTrue(report.error?.message.contains("Unrecognized selector") ?? false)
        XCTAssertEqual(report.tags?["crash.exception_name"], "NSInvalidArgumentException")
        XCTAssertEqual(report.tags?["crash.type"], "exception")
    }

    func testPersistExceptionWithNilReason() {
        store.persistException(
            name: "UnknownException",
            reason: nil,
            callStackSymbols: [],
            options: options,
            userPayload: nil
        )

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)
        XCTAssertTrue(reports.first?.error?.message.contains("UnknownException") ?? false)
    }

    // MARK: - Corrupt Files

    func testCorruptFilesAreRemovedOnLoad() {
        // Write a corrupt file
        let corruptFile = tempDir.appendingPathComponent("crash_corrupt.json")
        try? "not valid json".data(using: .utf8)?.write(to: corruptFile)

        // Also write a valid file
        store.persistReport(EventEnvelope(
            type: .error,
            operation: "valid",
            environment: "test",
            release: "1.0.0"
        ))

        let reports = store.loadReports()
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports.first?.operation, "valid")

        // Corrupt file should have been removed
        XCTAssertFalse(FileManager.default.fileExists(atPath: corruptFile.path))
    }

    // MARK: - Empty Directory

    func testLoadReportsFromEmptyDirectory() {
        let reports = store.loadReports()
        XCTAssertTrue(reports.isEmpty)
    }
}
