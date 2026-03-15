/// @file TraceContextTests.swift
/// @description Tests for W3C TraceContext parsing and serialization.
///
/// Tests Story 084 - iOS Swift SDK

import XCTest
@testable import JustAnalytics

final class TraceContextTests: XCTestCase {

    // MARK: - Generation

    func testGenerateTraceIdIs32HexChars() {
        let traceId = TraceContext.generateTraceId()
        XCTAssertEqual(traceId.count, 32)
        XCTAssertTrue(traceId.allSatisfy { $0.isHexDigit })
    }

    func testGenerateSpanIdIs16HexChars() {
        let spanId = TraceContext.generateSpanId()
        XCTAssertEqual(spanId.count, 16)
        XCTAssertTrue(spanId.allSatisfy { $0.isHexDigit })
    }

    func testGeneratedIdsAreUnique() {
        let ids = (0..<100).map { _ in TraceContext.generateTraceId() }
        XCTAssertEqual(Set(ids).count, ids.count, "Generated IDs should be unique")
    }

    // MARK: - Initialization

    func testDefaultInitialization() {
        let ctx = TraceContext()
        XCTAssertEqual(ctx.version, "00")
        XCTAssertEqual(ctx.traceId.count, 32)
        XCTAssertEqual(ctx.spanId.count, 16)
        XCTAssertEqual(ctx.traceFlags, "01")
        XCTAssertTrue(ctx.isSampled)
    }

    func testInitWithCustomValues() {
        let ctx = TraceContext(
            version: "00",
            traceId: "aaaabbbbccccddddeeee111122223333",
            spanId: "1122334455667788",
            traceFlags: "00"
        )
        XCTAssertEqual(ctx.traceId, "aaaabbbbccccddddeeee111122223333")
        XCTAssertEqual(ctx.spanId, "1122334455667788")
        XCTAssertFalse(ctx.isSampled)
    }

    // MARK: - Serialization

    func testToTraceparent() {
        let ctx = TraceContext(
            traceId: "4bf92f3577b34da6a3ce929d0e0e4736",
            spanId: "00f067aa0ba902b7",
            traceFlags: "01"
        )

        let traceparent = ctx.toTraceparent()
        XCTAssertEqual(traceparent, "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01")
    }

    // MARK: - Parsing

    func testFromTraceparentValid() {
        let input = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
        let ctx = TraceContext.fromTraceparent(input)

        XCTAssertNotNil(ctx)
        XCTAssertEqual(ctx?.version, "00")
        XCTAssertEqual(ctx?.traceId, "4bf92f3577b34da6a3ce929d0e0e4736")
        XCTAssertEqual(ctx?.spanId, "00f067aa0ba902b7")
        XCTAssertEqual(ctx?.traceFlags, "01")
        XCTAssertTrue(ctx?.isSampled ?? false)
    }

    func testFromTraceparentNotSampled() {
        let input = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-00"
        let ctx = TraceContext.fromTraceparent(input)

        XCTAssertNotNil(ctx)
        XCTAssertFalse(ctx?.isSampled ?? true)
    }

    func testFromTraceparentInvalidFormat() {
        XCTAssertNil(TraceContext.fromTraceparent("not-a-traceparent"))
        XCTAssertNil(TraceContext.fromTraceparent(""))
        XCTAssertNil(TraceContext.fromTraceparent("00-abc-def-01"))
    }

    func testFromTraceparentInvalidTraceId() {
        // All zeros is invalid
        let allZeros = "00-00000000000000000000000000000000-00f067aa0ba902b7-01"
        XCTAssertNil(TraceContext.fromTraceparent(allZeros))

        // Too short
        let tooShort = "00-4bf92f3577b34da6-00f067aa0ba902b7-01"
        XCTAssertNil(TraceContext.fromTraceparent(tooShort))

        // Non-hex characters
        let nonHex = "00-4bf92f3577b34da6a3ce929d0e0egzzz-00f067aa0ba902b7-01"
        XCTAssertNil(TraceContext.fromTraceparent(nonHex))
    }

    func testFromTraceparentInvalidSpanId() {
        // All zeros
        let allZeros = "00-4bf92f3577b34da6a3ce929d0e0e4736-0000000000000000-01"
        XCTAssertNil(TraceContext.fromTraceparent(allZeros))

        // Too short
        let tooShort = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa-01"
        XCTAssertNil(TraceContext.fromTraceparent(tooShort))
    }

    func testFromTraceparentInvalidVersion() {
        let nonHexVersion = "zz-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
        XCTAssertNil(TraceContext.fromTraceparent(nonHexVersion))
    }

    func testFromTraceparentTooManyParts() {
        let tooMany = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01-extra"
        XCTAssertNil(TraceContext.fromTraceparent(tooMany))
    }

    // MARK: - Round Trip

    func testRoundTrip() {
        let original = TraceContext(
            traceId: "4bf92f3577b34da6a3ce929d0e0e4736",
            spanId: "00f067aa0ba902b7",
            traceFlags: "01"
        )

        let serialized = original.toTraceparent()
        let parsed = TraceContext.fromTraceparent(serialized)

        XCTAssertEqual(parsed?.traceId, original.traceId)
        XCTAssertEqual(parsed?.spanId, original.spanId)
        XCTAssertEqual(parsed?.traceFlags, original.traceFlags)
    }

    // MARK: - Child Context

    func testChildInheritsTraceId() {
        let parent = TraceContext(
            traceId: "aaaabbbbccccddddeeee111122223333",
            traceFlags: "01"
        )
        let child = parent.child()

        XCTAssertEqual(child.traceId, parent.traceId)
        XCTAssertEqual(child.traceFlags, parent.traceFlags)
        XCTAssertNotEqual(child.spanId, parent.spanId)
    }

    // MARK: - Equatable

    func testEquality() {
        let a = TraceContext(
            traceId: "aaaabbbbccccddddeeee111122223333",
            spanId: "1122334455667788",
            traceFlags: "01"
        )
        let b = TraceContext(
            traceId: "aaaabbbbccccddddeeee111122223333",
            spanId: "1122334455667788",
            traceFlags: "01"
        )
        XCTAssertEqual(a, b)
    }

    func testInequality() {
        let a = TraceContext(traceId: "aaaabbbbccccddddeeee111122223333")
        let b = TraceContext(traceId: "bbbbccccddddeeee111122223333aaaa")
        XCTAssertNotEqual(a, b)
    }

    // MARK: - IsSampled

    func testIsSampled() {
        let sampled = TraceContext(traceFlags: "01")
        XCTAssertTrue(sampled.isSampled)

        let notSampled = TraceContext(traceFlags: "00")
        XCTAssertFalse(notSampled.isSampled)

        let flagsWith01Bit = TraceContext(traceFlags: "03")
        XCTAssertTrue(flagsWith01Bit.isSampled)

        let flagsWithout01Bit = TraceContext(traceFlags: "02")
        XCTAssertFalse(flagsWithout01Bit.isSampled)
    }
}
