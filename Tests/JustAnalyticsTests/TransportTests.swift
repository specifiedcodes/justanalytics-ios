/// @file TransportTests.swift
/// @description Tests for the Transport class.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class TransportTests: XCTestCase {
    private var transport: Transport!
    private var tempDir: URL!
    private var options: JustAnalyticsOptions!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ja-transport-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            environment: "test",
            release: "1.0.0",
            maxBatchSize: 5,
            flushInterval: 999, // High so it doesn't auto-flush during tests
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false,
            maxQueueSize: 10
        )
        transport = Transport(options: options, queueDirectory: tempDir)
    }

    override func tearDown() {
        transport.stop()
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - Enqueue Tests

    func testEnqueuePersistsEventToDisk() {
        let envelope = makeEnvelope(type: .error, operation: "test.error")
        transport.enqueue(envelope)

        let expectation = XCTestExpectation(description: "Event persisted")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            XCTAssertEqual(self.transport.pendingEventCount(), 1)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func testEnqueueMultipleEvents() {
        for i in 0..<3 {
            transport.enqueue(makeEnvelope(type: .span, operation: "test.\(i)"))
        }

        let expectation = XCTestExpectation(description: "Events persisted")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            XCTAssertEqual(self.transport.pendingEventCount(), 3)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - Queue Limit

    func testQueueEnforcesMaxSize() {
        // Max queue size is 10
        for i in 0..<15 {
            transport.enqueue(makeEnvelope(type: .log, operation: "test.\(i)"))
        }

        let expectation = XCTestExpectation(description: "Queue limit enforced")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let count = self.transport.pendingEventCount()
            XCTAssertLessThanOrEqual(count, 10)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
    }

    // MARK: - Clear Queue

    func testClearQueueRemovesAllEvents() {
        for i in 0..<5 {
            transport.enqueue(makeEnvelope(type: .span, operation: "test.\(i)"))
        }

        let expectation = XCTestExpectation(description: "Queue cleared")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.transport.clearQueue()
            XCTAssertEqual(self.transport.pendingEventCount(), 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - Pending Count

    func testPendingEventCountStartsAtZero() {
        XCTAssertEqual(transport.pendingEventCount(), 0)
    }

    // MARK: - Start and Stop

    func testStartAndStopDoNotCrash() {
        transport.start()
        transport.stop()
        // Should complete without error
    }

    func testFlushWithEmptyQueueDoesNotCrash() {
        transport.start()
        transport.flush()
        // Should complete without error
    }

    // MARK: - Helpers

    private func makeEnvelope(type: EventType, operation: String) -> EventEnvelope {
        EventEnvelope(
            type: type,
            operation: operation,
            description: "Test event",
            environment: "test",
            release: "1.0.0"
        )
    }
}
