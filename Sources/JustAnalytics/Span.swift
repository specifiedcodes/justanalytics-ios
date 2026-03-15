/// @file Span.swift
/// @description Span class for tracing operations in the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation

/// Represents a trace span for measuring operation duration.
///
/// Spans track the timing of operations like network requests, screen loads,
/// and app startup. They are organized in a tree structure via parent-child
/// relationships using W3C Trace Context.
///
/// Example:
/// ```swift
/// let span = Span(operation: "http.client", description: "GET /api/users")
/// // ... perform work ...
/// span.finish(status: .ok)
/// ```
public final class Span: @unchecked Sendable {
    /// The trace context for this span.
    public let traceContext: TraceContext

    /// The operation name (e.g., "http.client", "ui.load", "app.start").
    public let operation: String

    /// A human-readable description of this span.
    public let spanDescription: String?

    /// The parent span ID, if this is a child span.
    public let parentSpanId: String?

    /// Start time of the span.
    public let startTime: Date

    /// End time of the span (set when `finish()` is called).
    public private(set) var endTime: Date?

    /// The span status.
    public private(set) var status: SpanStatus = .unknown

    /// Tags attached to this span.
    public private(set) var tags: [String: String] = [:]

    /// Extra data for this span.
    public private(set) var data: [String: AnyCodable] = [:]

    /// Whether this span has been finished.
    public var isFinished: Bool { endTime != nil }

    /// Duration in milliseconds. Returns `nil` if not yet finished.
    public var durationMs: Double? {
        guard let endTime = endTime else { return nil }
        return endTime.timeIntervalSince(startTime) * 1000
    }

    /// Internal lock for thread-safe mutation.
    private let lock = NSLock()

    /// The callback invoked when this span finishes.
    private let onFinish: ((Span) -> Void)?

    /// Creates a new span.
    ///
    /// - Parameters:
    ///   - operation: The operation name.
    ///   - description: A human-readable description.
    ///   - traceContext: The trace context. Generates a new one if nil.
    ///   - parentSpanId: The parent span ID for child spans.
    ///   - startTime: The start time. Defaults to now.
    ///   - onFinish: Callback invoked when `finish()` is called.
    public init(
        operation: String,
        description: String? = nil,
        traceContext: TraceContext? = nil,
        parentSpanId: String? = nil,
        startTime: Date = Date(),
        onFinish: ((Span) -> Void)? = nil
    ) {
        self.operation = operation
        self.spanDescription = description
        self.traceContext = traceContext ?? TraceContext()
        self.parentSpanId = parentSpanId
        self.startTime = startTime
        self.onFinish = onFinish
    }

    /// Sets a tag on this span.
    ///
    /// - Parameters:
    ///   - key: The tag key.
    ///   - value: The tag value.
    public func setTag(key: String, value: String) {
        lock.lock()
        defer { lock.unlock() }
        guard !isFinished else { return }
        tags[key] = value
    }

    /// Sets extra data on this span.
    ///
    /// - Parameters:
    ///   - key: The data key.
    ///   - value: The data value.
    public func setData(key: String, value: Any) {
        lock.lock()
        defer { lock.unlock() }
        guard !isFinished else { return }
        data[key] = AnyCodable(value)
    }

    /// Finishes this span with the given status.
    ///
    /// After calling `finish()`, the span is immutable and will be enqueued
    /// for transport to the server.
    ///
    /// - Parameter status: The final status. Defaults to `.ok`.
    public func finish(status: SpanStatus = .ok) {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        self.endTime = Date()
        self.status = status
        lock.unlock()

        onFinish?(self)
    }

    /// Creates a child span with the same trace ID.
    ///
    /// - Parameters:
    ///   - operation: The child operation name.
    ///   - description: A description for the child span.
    /// - Returns: A new child `Span`.
    public func startChild(operation: String, description: String? = nil) -> Span {
        let childContext = TraceContext(
            traceId: traceContext.traceId,
            traceFlags: traceContext.traceFlags
        )
        return Span(
            operation: operation,
            description: description,
            traceContext: childContext,
            parentSpanId: traceContext.spanId,
            onFinish: onFinish
        )
    }

    /// Converts this span to an `EventEnvelope` for serialization.
    ///
    /// - Parameters:
    ///   - environment: The environment string.
    ///   - release: The release string.
    ///   - userPayload: Optional user information.
    /// - Returns: An `EventEnvelope` representing this span.
    func toEnvelope(environment: String, release: String, userPayload: UserPayload?) -> EventEnvelope {
        EventEnvelope(
            type: .span,
            timestamp: ISO8601DateFormatter.justAnalytics.string(from: startTime),
            traceId: traceContext.traceId,
            spanId: traceContext.spanId,
            parentSpanId: parentSpanId,
            operation: operation,
            description: spanDescription,
            durationMs: durationMs,
            status: status.rawValue,
            environment: environment,
            release: release,
            tags: tags.isEmpty ? nil : tags,
            data: data.isEmpty ? nil : data,
            user: userPayload
        )
    }
}
