/// @file JustAnalyticsTests.swift
/// @description Tests for the JustAnalytics public API facade.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class JustAnalyticsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        // Ensure clean state
        JustAnalytics.stop()
    }

    override func tearDown() {
        JustAnalytics.stop()
        super.tearDown()
    }

    // MARK: - Lifecycle Tests

    func testStartInitializesClient() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            environment: "test",
            release: "1.0.0-test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )

        JustAnalytics.start(options: options)

        XCTAssertTrue(JustAnalytics.isStarted)
        XCTAssertNotNil(JustAnalytics.client)
        XCTAssertEqual(JustAnalytics.client?.options.siteId, "test-site")
    }

    func testStartIsIdempotent() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )

        JustAnalytics.start(options: options)
        let firstClient = JustAnalytics.client

        JustAnalytics.start(options: options)
        let secondClient = JustAnalytics.client

        // Should be the same instance
        XCTAssertTrue(firstClient === secondClient)
    }

    func testStopClearsClient() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )

        JustAnalytics.start(options: options)
        XCTAssertTrue(JustAnalytics.isStarted)

        JustAnalytics.stop()
        XCTAssertFalse(JustAnalytics.isStarted)
        XCTAssertNil(JustAnalytics.client)
    }

    func testCanRestartAfterStop() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )

        JustAnalytics.start(options: options)
        JustAnalytics.stop()
        JustAnalytics.start(options: options)

        XCTAssertTrue(JustAnalytics.isStarted)
    }

    // MARK: - User Context Tests

    func testSetAndClearUser() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        JustAnalytics.start(options: options)

        let user = JustAnalyticsUser(id: "u1", email: "test@example.com", username: "tester")
        JustAnalytics.setUser(user)

        XCTAssertEqual(JustAnalytics.client?.user?.id, "u1")
        XCTAssertEqual(JustAnalytics.client?.user?.email, "test@example.com")
        XCTAssertEqual(JustAnalytics.client?.user?.username, "tester")

        JustAnalytics.clearUser()
        XCTAssertNil(JustAnalytics.client?.user)
    }

    // MARK: - Tag Tests

    func testSetTag() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        JustAnalytics.start(options: options)

        JustAnalytics.setTag(key: "team", value: "mobile")

        let tags = JustAnalytics.client?.mergedTags()
        XCTAssertEqual(tags?["team"], "mobile")
    }

    func testRemoveTag() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        JustAnalytics.start(options: options)

        JustAnalytics.setTag(key: "team", value: "mobile")
        JustAnalytics.removeTag(key: "team")

        let tags = JustAnalytics.client?.mergedTags()
        XCTAssertNil(tags?["team"])
    }

    // MARK: - Safe When Not Started

    func testMethodsDoNotCrashWhenNotStarted() {
        // These should all be no-ops, not crashes
        JustAnalytics.capture(exception: NSError(domain: "test", code: 1))
        JustAnalytics.capture(message: "test", level: .info)
        JustAnalytics.track(event: "test")
        JustAnalytics.setUser(JustAnalyticsUser(id: "1"))
        JustAnalytics.clearUser()
        JustAnalytics.setTag(key: "k", value: "v")
        JustAnalytics.removeTag(key: "k")
        JustAnalytics.flush()

        let span = JustAnalytics.startSpan(operation: "test")
        XCTAssertNil(span)
    }

    // MARK: - Span Creation

    func testStartSpanReturnsSpan() {
        let options = JustAnalyticsOptions(
            siteId: "test-site",
            apiKey: "ja_sk_test",
            enableCrashReporting: false,
            enableNetworkInstrumentation: false,
            enableAutoScreenTracking: false,
            enableAppStartTracking: false
        )
        JustAnalytics.start(options: options)

        let span = JustAnalytics.startSpan(operation: "test.op", description: "Test span")
        XCTAssertNotNil(span)
        XCTAssertEqual(span?.operation, "test.op")
        XCTAssertEqual(span?.spanDescription, "Test span")
        XCTAssertFalse(span?.isFinished ?? true)

        span?.finish()
        XCTAssertTrue(span?.isFinished ?? false)
    }
}
