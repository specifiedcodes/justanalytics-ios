/// @file SpanTests.swift
/// @description Tests for the Span class.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class SpanTests: XCTestCase {

    // MARK: - Initialization

    func testDefaultSpan() {
        let span = Span(operation: "test.op")

        XCTAssertEqual(span.operation, "test.op")
        XCTAssertNil(span.spanDescription)
        XCTAssertNil(span.parentSpanId)
        XCTAssertFalse(span.isFinished)
        XCTAssertNil(span.durationMs)
        XCTAssertEqual(span.status, .unknown)
        XCTAssertTrue(span.tags.isEmpty)
        XCTAssertTrue(span.data.isEmpty)
    }

    func testSpanWithDescription() {
        let span = Span(operation: "http.client", description: "GET /api/users")
        XCTAssertEqual(span.spanDescription, "GET /api/users")
    }

    func testSpanWithCustomTraceContext() {
        let ctx = TraceContext(traceId: "aaaa" + String(repeating: "0", count: 28))
        let span = Span(operation: "test", traceContext: ctx)
        XCTAssertEqual(span.traceContext.traceId, ctx.traceId)
    }

    func testSpanWithParentId() {
        let span = Span(operation: "child", parentSpanId: "1234567890abcdef")
        XCTAssertEqual(span.parentSpanId, "1234567890abcdef")
    }

    // MARK: - Tags and Data

    func testSetTag() {
        let span = Span(operation: "test")
        span.setTag(key: "http.method", value: "GET")
        span.setTag(key: "http.url", value: "https://example.com")

        XCTAssertEqual(span.tags["http.method"], "GET")
        XCTAssertEqual(span.tags["http.url"], "https://example.com")
    }

    func testSetData() {
        let span = Span(operation: "test")
        span.setData(key: "response.size", value: 1024)
        span.setData(key: "cached", value: true)

        XCTAssertEqual(span.data["response.size"], AnyCodable(1024))
        XCTAssertEqual(span.data["cached"], AnyCodable(true))
    }

    func testCannotSetTagAfterFinish() {
        let span = Span(operation: "test")
        span.finish()
        span.setTag(key: "late", value: "tag")

        XCTAssertNil(span.tags["late"])
    }

    func testCannotSetDataAfterFinish() {
        let span = Span(operation: "test")
        span.finish()
        span.setData(key: "late", value: "data")

        XCTAssertNil(span.data["late"])
    }

    // MARK: - Finish

    func testFinishSetsEndTime() {
        let span = Span(operation: "test")
        XCTAssertNil(span.endTime)

        span.finish()
        XCTAssertNotNil(span.endTime)
        XCTAssertTrue(span.isFinished)
    }

    func testFinishSetsStatus() {
        let span = Span(operation: "test")
        span.finish(status: .error)

        XCTAssertEqual(span.status, .error)
    }

    func testDefaultFinishStatusIsOk() {
        let span = Span(operation: "test")
        span.finish()

        XCTAssertEqual(span.status, .ok)
    }

    func testFinishIsIdempotent() {
        let span = Span(operation: "test")
        span.finish(status: .ok)
        let firstEnd = span.endTime

        span.finish(status: .error) // Should be ignored
        XCTAssertEqual(span.endTime, firstEnd)
        XCTAssertEqual(span.status, .ok)
    }

    func testDurationMs() {
        let start = Date()
        let span = Span(operation: "test", startTime: start)

        // Wait a small amount
        Thread.sleep(forTimeInterval: 0.05)
        span.finish()

        XCTAssertNotNil(span.durationMs)
        XCTAssertGreaterThan(span.durationMs!, 40) // At least 40ms
        XCTAssertLessThan(span.durationMs!, 500) // Sanity check
    }

    func testDurationMsNilBeforeFinish() {
        let span = Span(operation: "test")
        XCTAssertNil(span.durationMs)
    }

    // MARK: - Finish Callback

    func testOnFinishCallbackInvoked() {
        let expectation = XCTestExpectation(description: "onFinish called")

        let span = Span(operation: "test") { finishedSpan in
            XCTAssertTrue(finishedSpan.isFinished)
            XCTAssertEqual(finishedSpan.status, .ok)
            expectation.fulfill()
        }
        span.finish()

        wait(for: [expectation], timeout: 1)
    }

    func testOnFinishNotCalledTwice() {
        var callCount = 0

        let span = Span(operation: "test") { _ in
            callCount += 1
        }
        span.finish()
        span.finish()

        XCTAssertEqual(callCount, 1)
    }

    // MARK: - Child Spans

    func testStartChildSpan() {
        let parent = Span(operation: "parent")
        let child = parent.startChild(operation: "child", description: "Child op")

        XCTAssertEqual(child.operation, "child")
        XCTAssertEqual(child.spanDescription, "Child op")
        XCTAssertEqual(child.traceContext.traceId, parent.traceContext.traceId)
        XCTAssertEqual(child.parentSpanId, parent.traceContext.spanId)
        XCTAssertNotEqual(child.traceContext.spanId, parent.traceContext.spanId)
    }

    func testChildSpanInheritsOnFinish() {
        let expectation = XCTestExpectation(description: "Child onFinish called")

        let parent = Span(operation: "parent") { _ in
            expectation.fulfill()
        }
        let child = parent.startChild(operation: "child")
        child.finish()

        wait(for: [expectation], timeout: 1)
    }

    // MARK: - Envelope Conversion

    func testToEnvelope() {
        let span = Span(operation: "http.client", description: "GET /api")
        span.setTag(key: "http.method", value: "GET")
        span.finish(status: .ok)

        let envelope = span.toEnvelope(
            environment: "test",
            release: "1.0.0",
            userPayload: UserPayload(id: "u1", email: "a@b.com")
        )

        XCTAssertEqual(envelope.type, .span)
        XCTAssertEqual(envelope.operation, "http.client")
        XCTAssertEqual(envelope.description, "GET /api")
        XCTAssertEqual(envelope.status, "ok")
        XCTAssertEqual(envelope.environment, "test")
        XCTAssertEqual(envelope.release, "1.0.0")
        XCTAssertEqual(envelope.traceId, span.traceContext.traceId)
        XCTAssertEqual(envelope.spanId, span.traceContext.spanId)
        XCTAssertNotNil(envelope.durationMs)
        XCTAssertEqual(envelope.tags?["http.method"], "GET")
        XCTAssertEqual(envelope.user?.id, "u1")
        XCTAssertEqual(envelope.source, "mobile")
        XCTAssertEqual(envelope.platform, "ios")
    }

    // MARK: - Thread Safety

    func testConcurrentTagSetting() {
        let span = Span(operation: "test")
        let queue = DispatchQueue(label: "test", attributes: .concurrent)
        let group = DispatchGroup()

        for i in 0..<100 {
            group.enter()
            queue.async {
                span.setTag(key: "key-\(i)", value: "value-\(i)")
                group.leave()
            }
        }

        group.wait()
        span.finish()

        XCTAssertTrue(span.isFinished)
        XCTAssertEqual(span.tags.count, 100)
    }

    func testConcurrentFinish() {
        var finishCount = 0
        let lock = NSLock()

        let span = Span(operation: "test") { _ in
            lock.lock()
            finishCount += 1
            lock.unlock()
        }

        let queue = DispatchQueue(label: "test", attributes: .concurrent)
        let group = DispatchGroup()

        for _ in 0..<50 {
            group.enter()
            queue.async {
                span.finish()
                group.leave()
            }
        }

        group.wait()
        XCTAssertEqual(finishCount, 1, "Finish callback should only be called once")
    }
}
