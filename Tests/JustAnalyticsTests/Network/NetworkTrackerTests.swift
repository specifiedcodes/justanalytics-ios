/// @file NetworkTrackerTests.swift
/// @description Tests for NetworkTracker.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class NetworkTrackerTests: XCTestCase {
    private var tracker: NetworkTracker!
    private var client: Client!
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ja-network-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            apiURL: URL(string: "https://api.justanalytics.app")!,
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        let transport = Transport(options: options, queueDirectory: tempDir)
        client = Client(options: options, transport: transport)

        tracker = NetworkTracker.shared
        tracker.client = client
        tracker.excludedURLPatterns = []
        tracker.reset()
    }

    override func tearDown() {
        tracker.reset()
        tracker.client = nil
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // MARK: - URL Filtering

    func testShouldTrackNormalURL() {
        let url = URL(string: "https://example.com/api/data")!
        XCTAssertTrue(tracker.shouldTrack(url: url))
    }

    func testShouldNotTrackOwnAPIURL() {
        let url = URL(string: "https://api.justanalytics.app/api/ingest/spans")!
        XCTAssertFalse(tracker.shouldTrack(url: url))
    }

    func testShouldNotTrackExcludedPatterns() {
        tracker.excludedURLPatterns = ["internal.corp.com", "analytics.google.com"]

        let url1 = URL(string: "https://internal.corp.com/api")!
        XCTAssertFalse(tracker.shouldTrack(url: url1))

        let url2 = URL(string: "https://analytics.google.com/collect")!
        XCTAssertFalse(tracker.shouldTrack(url: url2))

        let url3 = URL(string: "https://example.com/api")!
        XCTAssertTrue(tracker.shouldTrack(url: url3))
    }

    // MARK: - Start Request

    func testStartRequestInjectsTraceparent() {
        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        let modified = tracker.startRequest(request, taskId: "task-1")

        let traceparent = modified.value(forHTTPHeaderField: "traceparent")
        XCTAssertNotNil(traceparent)

        // Validate traceparent format: 00-{32hex}-{16hex}-{2hex}
        let parts = traceparent!.split(separator: "-")
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(parts[0], "00")
        XCTAssertEqual(parts[1].count, 32)
        XCTAssertEqual(parts[2].count, 16)
        XCTAssertEqual(parts[3].count, 2)
    }

    func testStartRequestCreatesActiveSpan() {
        XCTAssertEqual(tracker.activeSpanCount, 0)

        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        _ = tracker.startRequest(request, taskId: "task-1")

        XCTAssertEqual(tracker.activeSpanCount, 1)
    }

    func testStartRequestDoesNotTrackExcludedURL() {
        let request = URLRequest(url: URL(string: "https://api.justanalytics.app/api/ingest/spans")!)
        let modified = tracker.startRequest(request, taskId: "task-1")

        // Should not inject traceparent for own API
        XCTAssertNil(modified.value(forHTTPHeaderField: "traceparent"))
        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    // MARK: - Finish Request

    func testFinishRequestWithSuccessfulResponse() {
        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        _ = tracker.startRequest(request, taskId: "task-1")

        let response = HTTPURLResponse(
            url: URL(string: "https://example.com/api")!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )
        tracker.finishRequest(taskId: "task-1", response: response, error: nil)

        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    func testFinishRequestWithErrorResponse() {
        client.start()

        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        _ = tracker.startRequest(request, taskId: "task-2")

        let response = HTTPURLResponse(
            url: URL(string: "https://example.com/api")!,
            statusCode: 500,
            httpVersion: nil,
            headerFields: nil
        )
        tracker.finishRequest(taskId: "task-2", response: response, error: nil)

        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    func testFinishRequestWithNetworkError() {
        client.start()

        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        _ = tracker.startRequest(request, taskId: "task-3")

        let error = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorTimedOut,
            userInfo: [NSLocalizedDescriptionKey: "The request timed out."]
        )
        tracker.finishRequest(taskId: "task-3", response: nil, error: error)

        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    func testFinishRequestForUnknownTaskId() {
        // Should not crash
        tracker.finishRequest(taskId: "nonexistent", response: nil, error: nil)
        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    // MARK: - Multiple Concurrent Requests

    func testMultipleConcurrentRequests() {
        for i in 0..<10 {
            let request = URLRequest(url: URL(string: "https://example.com/api/\(i)")!)
            _ = tracker.startRequest(request, taskId: "task-\(i)")
        }

        XCTAssertEqual(tracker.activeSpanCount, 10)

        for i in 0..<10 {
            let response = HTTPURLResponse(
                url: URL(string: "https://example.com/api/\(i)")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )
            tracker.finishRequest(taskId: "task-\(i)", response: response, error: nil)
        }

        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    // MARK: - Reset

    func testReset() {
        let request = URLRequest(url: URL(string: "https://example.com/api")!)
        _ = tracker.startRequest(request, taskId: "task-1")
        XCTAssertEqual(tracker.activeSpanCount, 1)

        tracker.reset()
        XCTAssertEqual(tracker.activeSpanCount, 0)
    }

    // MARK: - Thread Safety

    func testConcurrentStartAndFinish() {
        let queue = DispatchQueue(label: "test", attributes: .concurrent)
        let group = DispatchGroup()

        for i in 0..<50 {
            group.enter()
            queue.async {
                let request = URLRequest(url: URL(string: "https://example.com/\(i)")!)
                _ = self.tracker.startRequest(request, taskId: "concurrent-\(i)")

                let response = HTTPURLResponse(
                    url: URL(string: "https://example.com/\(i)")!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )
                self.tracker.finishRequest(taskId: "concurrent-\(i)", response: response, error: nil)
                group.leave()
            }
        }

        group.wait()
        XCTAssertEqual(tracker.activeSpanCount, 0)
    }
}
