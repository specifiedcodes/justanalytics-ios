/// @file Types.swift
/// @description Shared types and enums for the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation

/// The SDK version string.
public let justAnalyticsSDKVersion = "1.0.0"

/// Log level for captured messages.
public enum JustAnalyticsLevel: String, Codable, Sendable {
    case debug = "debug"
    case info = "info"
    case warning = "warning"
    case error = "error"
    case fatal = "fatal"
}

/// The source platform identifier.
public enum JustAnalyticsPlatform: String, Codable, Sendable {
    case ios = "ios"
}

/// The source type for events.
public enum JustAnalyticsSource: String, Codable, Sendable {
    case mobile = "mobile"
}

/// Span status values aligned with OpenTelemetry conventions.
public enum SpanStatus: String, Codable, Sendable {
    case ok = "ok"
    case error = "error"
    case cancelled = "cancelled"
    case unknown = "unknown"
}

/// Represents a serializable event envelope sent to the server.
public struct EventEnvelope: Codable, Sendable {
    /// The type of event: "error", "span", "log".
    public let type: EventType
    /// Timestamp in ISO 8601 format.
    public let timestamp: String
    /// The trace ID (W3C format, 32 hex chars).
    public let traceId: String
    /// The span ID (16 hex chars).
    public let spanId: String
    /// Optional parent span ID.
    public let parentSpanId: String?
    /// The operation name.
    public let operation: String
    /// Description / message.
    public let description: String?
    /// Duration in milliseconds (for spans).
    public let durationMs: Double?
    /// Span status.
    public let status: String?
    /// The source platform.
    public let source: String
    /// The platform identifier.
    public let platform: String
    /// The environment.
    public let environment: String
    /// The release version.
    public let release: String
    /// Tags attached to this event.
    public let tags: [String: String]?
    /// Extra data attached to this event.
    public let data: [String: AnyCodable]?
    /// User information.
    public let user: UserPayload?
    /// Error-specific fields.
    public let error: ErrorPayload?
    /// HTTP-specific fields.
    public let http: HTTPPayload?
    /// Log level (for log events).
    public let level: String?
    /// Log message (for log events).
    public let message: String?

    public init(
        type: EventType,
        timestamp: String = ISO8601DateFormatter.justAnalytics.string(from: Date()),
        traceId: String = TraceContext.generateTraceId(),
        spanId: String = TraceContext.generateSpanId(),
        parentSpanId: String? = nil,
        operation: String,
        description: String? = nil,
        durationMs: Double? = nil,
        status: String? = nil,
        source: String = JustAnalyticsSource.mobile.rawValue,
        platform: String = JustAnalyticsPlatform.ios.rawValue,
        environment: String = "production",
        release: String = "1.0.0",
        tags: [String: String]? = nil,
        data: [String: AnyCodable]? = nil,
        user: UserPayload? = nil,
        error: ErrorPayload? = nil,
        http: HTTPPayload? = nil,
        level: String? = nil,
        message: String? = nil
    ) {
        self.type = type
        self.timestamp = timestamp
        self.traceId = traceId
        self.spanId = spanId
        self.parentSpanId = parentSpanId
        self.operation = operation
        self.description = description
        self.durationMs = durationMs
        self.status = status
        self.source = source
        self.platform = platform
        self.environment = environment
        self.release = release
        self.tags = tags
        self.data = data
        self.user = user
        self.error = error
        self.http = http
        self.level = level
        self.message = message
    }
}

/// The type of event being sent.
public enum EventType: String, Codable, Sendable {
    case error = "error"
    case span = "span"
    case log = "log"
}

/// User information payload.
public struct UserPayload: Codable, Sendable {
    public let id: String?
    public let email: String?
    public let username: String?

    public init(id: String? = nil, email: String? = nil, username: String? = nil) {
        self.id = id
        self.email = email
        self.username = username
    }
}

/// Error information payload.
public struct ErrorPayload: Codable, Sendable {
    public let type: String
    public let message: String
    public let stacktrace: String?

    public init(type: String, message: String, stacktrace: String? = nil) {
        self.type = type
        self.message = message
        self.stacktrace = stacktrace
    }
}

/// HTTP request information payload.
public struct HTTPPayload: Codable, Sendable {
    public let method: String?
    public let url: String?
    public let statusCode: Int?

    public init(method: String? = nil, url: String? = nil, statusCode: Int? = nil) {
        self.method = method
        self.url = url
        self.statusCode = statusCode
    }

    enum CodingKeys: String, CodingKey {
        case method
        case url
        case statusCode = "status_code"
    }
}

// MARK: - AnyCodable

/// A type-erased Codable wrapper for heterogeneous dictionaries.
public struct AnyCodable: Codable, Sendable, Equatable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "AnyCodable cannot decode value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case is NSNull:
            try container.encodeNil()
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dict as [String: Any]:
            try container.encode(dict.mapValues { AnyCodable($0) })
        default:
            try container.encode(String(describing: value))
        }
    }

    public static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        switch (lhs.value, rhs.value) {
        case (is NSNull, is NSNull):
            return true
        case let (l as Bool, r as Bool):
            return l == r
        case let (l as Int, r as Int):
            return l == r
        case let (l as Double, r as Double):
            return l == r
        case let (l as String, r as String):
            return l == r
        default:
            return false
        }
    }
}

// MARK: - ISO8601DateFormatter Extension

extension ISO8601DateFormatter {
    /// Shared formatter configured for JustAnalytics timestamp format.
    public static let justAnalytics: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

// MARK: - Helpers

/// Convert `[String: Any]` to `[String: AnyCodable]` for serialization.
public func wrapExtra(_ dict: [String: Any]) -> [String: AnyCodable] {
    dict.mapValues { AnyCodable($0) }
}
