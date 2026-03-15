/// @file ClientTests.swift
/// @description Tests for the Client class.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class ClientTests: XCTestCase {
    private var client: Client!
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ja-client-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test_key",
            environment: "test",
            release: "1.0.0-test",
            maxBatchSize: 100,
            flushInterval: 999,
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false,
            debug: false
        )
        let transport = Transport(options: options, queueDirectory: tempDir)
        client = Client(options: options, transport: transport)
    }

    override func tearDown() {
        client.stop()
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - Initialization

    func testClientStartsSuccessfully() {
        client.start()
        XCTAssertTrue(client.isStarted)
    }

    func testClientStartIsIdempotent() {
        client.start()
        client.start() // Should not crash or double-start
        XCTAssertTrue(client.isStarted)
    }

    func testClientStops() {
        client.start()
        client.stop()
        XCTAssertFalse(client.isStarted)
    }

    // MARK: - User Context

    func testUserGetSet() {
        let user = JustAnalyticsUser(id: "user-1", email: "a@b.com", username: "alice")
        client.user = user

        XCTAssertEqual(client.user?.id, "user-1")
        XCTAssertEqual(client.user?.email, "a@b.com")
        XCTAssertEqual(client.user?.username, "alice")
    }

    func testUserPayload() {
        client.user = JustAnalyticsUser(id: "u1", email: "u@e.com")

        let payload = client.userPayload
        XCTAssertEqual(payload?.id, "u1")
        XCTAssertEqual(payload?.email, "u@e.com")
    }

    func testUserPayloadNilWhenNoUser() {
        XCTAssertNil(client.userPayload)
    }

    // MARK: - Tags

    func testSetAndMergeTags() {
        client.setTag(key: "env", value: "test")
        client.setTag(key: "team", value: "mobile")

        let tags = client.mergedTags()
        XCTAssertEqual(tags["env"], "test")
        XCTAssertEqual(tags["team"], "mobile")
    }

    func testMergedTagsWithExtraTags() {
        client.setTag(key: "global", value: "yes")

        let merged = client.mergedTags(with: ["local": "yes", "global": "overridden"])
        XCTAssertEqual(merged["global"], "overridden")
        XCTAssertEqual(merged["local"], "yes")
    }

    func testRemoveTag() {
        client.setTag(key: "remove-me", value: "val")
        client.removeTag(key: "remove-me")

        let tags = client.mergedTags()
        XCTAssertNil(tags["remove-me"])
    }

    // MARK: - Event Capture

    func testCaptureExceptionEnqueuesEvent() {
        client.start()

        let error = NSError(domain: "TestDomain", code: 42, userInfo: [
            NSLocalizedDescriptionKey: "Test error message"
        ])
        client.captureException(error, tags: ["module": "auth"])

        // Give async work a moment
        let expectation = XCTestExpectation(description: "Event enqueued")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let count = self.client.transport.pendingEventCount()
            XCTAssertGreaterThan(count, 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func testCaptureMessageEnqueuesEvent() {
        client.start()

        client.captureMessage("Hello world", level: .info)

        let expectation = XCTestExpectation(description: "Event enqueued")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let count = self.client.transport.pendingEventCount()
            XCTAssertGreaterThan(count, 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func testTrackEventEnqueuesEvent() {
        client.start()

        client.trackEvent("purchase", properties: ["amount": 99.99])

        let expectation = XCTestExpectation(description: "Event enqueued")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let count = self.client.transport.pendingEventCount()
            XCTAssertGreaterThan(count, 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - Span Capture

    func testStartSpanCreatesSpan() {
        client.start()

        let span = client.startSpan(operation: "test.op", description: "Test")
        XCTAssertEqual(span.operation, "test.op")
        XCTAssertEqual(span.spanDescription, "Test")
        XCTAssertFalse(span.isFinished)
    }

    func testFinishedSpanIsEnqueued() {
        client.start()

        let span = client.startSpan(operation: "test.op")
        span.finish(status: .ok)

        let expectation = XCTestExpectation(description: "Span enqueued")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let count = self.client.transport.pendingEventCount()
            XCTAssertGreaterThan(count, 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    func testUnfinishedSpanIsNotCaptured() {
        client.start()

        let span = Span(operation: "unfinished")
        client.captureSpan(span) // Should be a no-op

        let expectation = XCTestExpectation(description: "Check queue")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let count = self.client.transport.pendingEventCount()
            XCTAssertEqual(count, 0)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }

    // MARK: - Trace Context

    func testTraceContextPropagation() {
        let context = TraceContext(traceId: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        client.currentTraceContext = context

        let span = client.startSpan(operation: "child")
        XCTAssertEqual(span.traceContext.traceId, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        XCTAssertEqual(span.parentSpanId, context.spanId)
    }

    func testSpanGetsNewTraceContextWhenNoParent() {
        client.currentTraceContext = nil

        let span = client.startSpan(operation: "root")
        XCTAssertNotNil(span.traceContext.traceId)
        XCTAssertNil(span.parentSpanId)
    }
}
