/// @file URLSessionInstrumentation.swift
/// @description URLProtocol-based interception of network requests.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Registers a custom `URLProtocol` subclass to intercept all `URLSession` requests.
/// Each request is tracked as an HTTP span with `traceparent` header injection.

import Foundation

/// Manages URLProtocol registration for automatic network instrumentation.
public enum URLSessionInstrumentation {
    /// Whether instrumentation is currently installed.
    private(set) static var isInstalled = false

    /// Installs network instrumentation by registering our URLProtocol.
    ///
    /// - Parameter client: The JustAnalytics client for span capture.
    static func install(client: Client) {
        guard !isInstalled else { return }
        isInstalled = true
        NetworkTracker.shared.client = client
        URLProtocol.registerClass(JustAnalyticsURLProtocol.self)
    }

    /// Uninstalls network instrumentation.
    static func uninstall() {
        guard isInstalled else { return }
        isInstalled = false
        URLProtocol.unregisterClass(JustAnalyticsURLProtocol.self)
        NetworkTracker.shared.client = nil
    }
}

/// Custom URLProtocol that intercepts network requests for tracing.
///
/// This protocol:
/// 1. Creates an HTTP span for each request
/// 2. Injects the `traceparent` header for distributed tracing
/// 3. Captures response status codes and errors
/// 4. Finishes the span with appropriate status
public final class JustAnalyticsURLProtocol: URLProtocol {
    /// Key used to mark requests that have already been instrumented.
    private static let handledKey = "com.justanalytics.handled"

    /// The actual data task performing the request.
    private var dataTask: URLSessionDataTask?

    /// The session used for the actual request (not instrumented).
    private lazy var internalSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [] // Prevent recursion
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    /// Unique identifier for this request task.
    private var taskId: String = ""

    /// Accumulated response data.
    private var responseData = Data()

    // MARK: - URLProtocol Overrides

    public override class func canInit(with request: URLRequest) -> Bool {
        // Don't handle requests already being handled
        guard URLProtocol.property(forKey: handledKey, in: request) == nil else {
            return false
        }

        // Only handle HTTP/HTTPS
        guard let scheme = request.url?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return false
        }

        // Check if we should track this URL
        guard let url = request.url, NetworkTracker.shared.shouldTrack(url: url) else {
            return false
        }

        return true
    }

    public override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    public override func startLoading() {
        // Mark request as handled to prevent recursion
        let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
        URLProtocol.setProperty(true, forKey: Self.handledKey, in: mutableRequest)

        // Generate task ID
        taskId = UUID().uuidString

        // Start tracking (injects traceparent header)
        let trackedRequest = NetworkTracker.shared.startRequest(
            mutableRequest as URLRequest,
            taskId: taskId
        )

        // Update the mutable request with traceparent
        if let traceparent = trackedRequest.value(forHTTPHeaderField: "traceparent") {
            mutableRequest.setValue(traceparent, forHTTPHeaderField: "traceparent")
        }

        // Perform actual request
        dataTask = internalSession.dataTask(with: mutableRequest as URLRequest)
        dataTask?.resume()
    }

    public override func stopLoading() {
        dataTask?.cancel()
        dataTask = nil
    }
}

// MARK: - URLSessionDataDelegate

extension JustAnalyticsURLProtocol: URLSessionDataDelegate {
    public func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        completionHandler(.allow)
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        responseData.append(data)
        client?.urlProtocol(self, didLoad: data)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Finish tracking
        NetworkTracker.shared.finishRequest(
            taskId: taskId,
            response: task.response,
            error: error
        )

        if let error = error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}
