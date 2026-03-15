/// @file User.swift
/// @description User model for the JustAnalytics iOS SDK.
///
/// Implements Story 084 - iOS Swift SDK

import Foundation

/// Represents a user for event attribution.
///
/// Set the current user via `JustAnalytics.setUser(_:)` to associate
/// all subsequent events with this user.
///
/// Example:
/// ```swift
/// let user = JustAnalyticsUser(id: "user_123", email: "alice@example.com")
/// JustAnalytics.setUser(user)
/// ```
public struct JustAnalyticsUser: Sendable, Equatable {
    /// The unique user identifier.
    public let id: String?

    /// The user's email address.
    public let email: String?

    /// The user's display name or username.
    public let username: String?

    /// Creates a new user.
    ///
    /// - Parameters:
    ///   - id: The unique user identifier.
    ///   - email: The user's email address.
    ///   - username: The user's display name.
    public init(id: String? = nil, email: String? = nil, username: String? = nil) {
        self.id = id
        self.email = email
        self.username = username
    }

    /// Converts this user to a `UserPayload` for serialization.
    func toPayload() -> UserPayload {
        UserPayload(id: id, email: email, username: username)
    }
}
