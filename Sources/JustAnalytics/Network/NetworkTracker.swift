/// @file NetworkTracker.swift
/// @description Tracks network requests as spans for distributed tracing.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation

/// Manages network request spans and trace context propagation.
///
/// Each intercepted HTTP request creates a span with the operation `http.client`.
/// The `traceparent` header is injected for distributed tracing with server-side SDKs.
public final class NetworkTracker: @unchecked Sendable {
    /// Shared singleton instance.
    public static let shared = NetworkTracker()

    /// Active spans keyed by task identifier.
    private var activeSpans: [String: Span] = [:]
    private let lock = NSLock()

    /// Weak reference to the client for span capture.
    weak var client: Client?

    /// URLs to exclude from tracking (e.g., the SDK's own API endpoints).
    var excludedURLPatterns: [String] = []

    private init() {}

    /// Determines whether a URL should be tracked.
    ///
    /// - Parameter url: The request URL.
    /// - Returns: `true` if the URL should be instrumented.
    func shouldTrack(url: URL) -> Bool {
        let urlString = url.absoluteString
        // Don't track our own API calls
        if let client = client {
            let apiBase = client.options.apiURL.absoluteString
            if urlString.hasPrefix(apiBase) {
                return false
            }
        }
        // Check excluded patterns
        for pattern in excludedURLPatterns {
            if urlString.contains(pattern) {
                return false
            }
        }
        return true
    }

    /// Starts tracking a network request.
    ///
    /// - Parameters:
    ///   - request: The URL request being made.
    ///   - taskId: A unique identifier for this request task.
    /// - Returns: A modified request with the `traceparent` header injected, or the
    ///   original request if tracking is disabled for this URL.
    func startRequest(_ request: URLRequest, taskId: String) -> URLRequest {
        guard let url = request.url, shouldTrack(url: url) else {
            return request
        }

        let method = request.httpMethod ?? "GET"
        let description = "\(method) \(url.host ?? "")\(url.path)"

        let span: Span
        if let client = client {
            span = client.startSpan(operation: "http.client", description: description)
        } else {
            span = Span(operation: "http.client", description: description)
        }

        span.setTag(key: "http.method", value: method)
        span.setTag(key: "http.url", value: url.absoluteString)
        if let host = url.host {
            span.setTag(key: "http.host", value: host)
        }

        // Store span
        lock.lock()
        activeSpans[taskId] = span
        lock.unlock()

        // Inject traceparent header
        var mutableRequest = request
        mutableRequest.setValue(
            span.traceContext.toTraceparent(),
            forHTTPHeaderField: "traceparent"
        )

        return mutableRequest
    }

    /// Finishes tracking a network request.
    ///
    /// - Parameters:
    ///   - taskId: The task identifier.
    ///   - response: The HTTP response, if any.
    ///   - error: The error, if any.
    func finishRequest(taskId: String, response: URLResponse?, error: Error?) {
        lock.lock()
        guard let span = activeSpans.removeValue(forKey: taskId) else {
            lock.unlock()
            return
        }
        lock.unlock()

        if let httpResponse = response as? HTTPURLResponse {
            span.setTag(key: "http.status_code", value: String(httpResponse.statusCode))
            span.setData(key: "http.response.status_code", value: httpResponse.statusCode)

            if httpResponse.statusCode >= 400 {
                span.setTag(key: "http.error", value: "true")
                span.finish(status: .error)

                // Also capture as an error event
                if let client = client {
                    let errorEnvelope = EventEnvelope(
                        type: .error,
                        traceId: span.traceContext.traceId,
                        spanId: span.traceContext.spanId,
                        parentSpanId: span.parentSpanId,
                        operation: "http.error",
                        description: "HTTP \(httpResponse.statusCode) \(span.spanDescription ?? "")",
                        status: SpanStatus.error.rawValue,
                        environment: client.options.environment,
                        release: client.options.release,
                        tags: span.tags,
                        user: client.userPayload,
                        error: ErrorPayload(
                            type: "HTTPError",
                            message: "HTTP \(httpResponse.statusCode)",
                            stacktrace: nil
                        ),
                        http: HTTPPayload(
                            method: span.tags["http.method"],
                            url: span.tags["http.url"],
                            statusCode: httpResponse.statusCode
                        )
                    )
                    client.transport.enqueue(errorEnvelope)
                }
                return
            }
        }

        if let error = error {
            span.setTag(key: "error", value: "true")
            span.setData(key: "error.message", value: error.localizedDescription)

            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
                span.setTag(key: "http.timeout", value: "true")
            }

            span.finish(status: .error)

            // Capture network error
            if let client = client {
                let errorEnvelope = EventEnvelope(
                    type: .error,
                    traceId: span.traceContext.traceId,
                    spanId: span.traceContext.spanId,
                    parentSpanId: span.parentSpanId,
                    operation: "http.error",
                    description: error.localizedDescription,
                    status: SpanStatus.error.rawValue,
                    environment: client.options.environment,
                    release: client.options.release,
                    tags: span.tags,
                    user: client.userPayload,
                    error: ErrorPayload(
                        type: "NetworkError",
                        message: error.localizedDescription,
                        stacktrace: nil
                    ),
                    http: HTTPPayload(
                        method: span.tags["http.method"],
                        url: span.tags["http.url"],
                        statusCode: nil
                    )
                )
                client.transport.enqueue(errorEnvelope)
            }
            return
        }

        span.finish(status: .ok)
    }

    /// Returns the count of currently active spans.
    var activeSpanCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return activeSpans.count
    }

    /// Clears all active spans (for testing).
    func reset() {
        lock.lock()
        activeSpans.removeAll()
        lock.unlock()
    }
}
