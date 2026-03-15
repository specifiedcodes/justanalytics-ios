/// @file TraceContext.swift
/// @description W3C Trace Context (traceparent) parsing and serialization.
///
/// Implements Story 084 - iOS Swift SDK
/// References: https://www.w3.org/TR/trace-context/

import Foundation

/// W3C Trace Context utilities for distributed tracing.
///
/// Generates and parses `traceparent` headers in the format:
/// `{version}-{traceId}-{parentId}-{traceFlags}`
///
/// Example: `00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01`
public struct TraceContext: Sendable, Equatable {
    /// The trace version (always "00").
    public let version: String

    /// 32 hex character trace ID.
    public let traceId: String

    /// 16 hex character span/parent ID.
    public let spanId: String

    /// Trace flags (e.g., "01" for sampled).
    public let traceFlags: String

    /// Whether this trace is sampled (flag bit 0).
    public var isSampled: Bool {
        guard let flags = UInt8(traceFlags, radix: 16) else { return false }
        return (flags & 0x01) != 0
    }

    /// Creates a new trace context.
    ///
    /// - Parameters:
    ///   - version: The version string. Defaults to "00".
    ///   - traceId: The 32 hex char trace ID. If nil, generates a new one.
    ///   - spanId: The 16 hex char span ID. If nil, generates a new one.
    ///   - traceFlags: The trace flags. Defaults to "01" (sampled).
    public init(
        version: String = "00",
        traceId: String? = nil,
        spanId: String? = nil,
        traceFlags: String = "01"
    ) {
        self.version = version
        self.traceId = traceId ?? Self.generateTraceId()
        self.spanId = spanId ?? Self.generateSpanId()
        self.traceFlags = traceFlags
    }

    /// Serializes this context to a `traceparent` header value.
    ///
    /// - Returns: A string in the format `{version}-{traceId}-{spanId}-{traceFlags}`.
    public func toTraceparent() -> String {
        "\(version)-\(traceId)-\(spanId)-\(traceFlags)"
    }

    /// Parses a `traceparent` header value into a `TraceContext`.
    ///
    /// - Parameter traceparent: The header value string.
    /// - Returns: A `TraceContext` if parsing succeeds, `nil` otherwise.
    public static func fromTraceparent(_ traceparent: String) -> TraceContext? {
        let parts = traceparent.split(separator: "-").map(String.init)
        guard parts.count == 4 else { return nil }

        let version = parts[0]
        let traceId = parts[1]
        let spanId = parts[2]
        let traceFlags = parts[3]

        // Validate version
        guard version.count == 2, version.allSatisfy({ $0.isHexDigit }) else { return nil }

        // Validate trace ID: 32 hex chars, not all zeros
        guard traceId.count == 32,
              traceId.allSatisfy({ $0.isHexDigit }),
              traceId != String(repeating: "0", count: 32) else {
            return nil
        }

        // Validate span ID: 16 hex chars, not all zeros
        guard spanId.count == 16,
              spanId.allSatisfy({ $0.isHexDigit }),
              spanId != String(repeating: "0", count: 16) else {
            return nil
        }

        // Validate trace flags: 2 hex chars
        guard traceFlags.count == 2, traceFlags.allSatisfy({ $0.isHexDigit }) else { return nil }

        return TraceContext(
            version: version,
            traceId: traceId,
            spanId: spanId,
            traceFlags: traceFlags
        )
    }

    /// Generates a random 32 hex character trace ID.
    public static func generateTraceId() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Generates a random 16 hex character span ID.
    public static func generateSpanId() -> String {
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Creates a child context with the same trace ID but a new span ID.
    ///
    /// - Returns: A new `TraceContext` inheriting the trace ID.
    public func child() -> TraceContext {
        TraceContext(
            version: version,
            traceId: traceId,
            spanId: nil,
            traceFlags: traceFlags
        )
    }
}
