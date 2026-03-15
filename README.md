# JustAnalytics iOS SDK

Official iOS SDK for [JustAnalytics](https://justanalytics.app) — end-to-end observability for your iOS apps.

Captures crashes, network errors, screen transitions, and performance metrics with zero configuration.

## Requirements

- iOS 15.0+
- Swift 5.9+
- Xcode 15+

## Installation

### Swift Package Manager

Add the following to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/justanalytics/ios-sdk.git", from: "1.0.0")
]
```

Or in Xcode: **File > Add Package Dependencies** and enter the repository URL.

## Quick Start

```swift
import JustAnalytics

// Initialize in AppDelegate or @main App
JustAnalytics.start(options: JustAnalyticsOptions(
    siteId: "your-site-id",
    apiKey: "ja_sk_your_api_key",
    environment: "production",
    release: "1.0.0"
))
```

## Usage

### User Context

```swift
JustAnalytics.setUser(JustAnalyticsUser(
    id: "user_42",
    email: "alice@example.com",
    username: "alice"
))

// Clear on logout
JustAnalytics.clearUser()
```

### Error Capture

```swift
do {
    try riskyOperation()
} catch {
    JustAnalytics.capture(exception: error, tags: ["module": "payment"])
}
```

### Log Messages

```swift
JustAnalytics.capture(message: "User completed onboarding", level: .info)
JustAnalytics.capture(message: "Payment processing slow", level: .warning)
```

### Custom Events

```swift
JustAnalytics.track(event: "purchase_complete", properties: [
    "product_id": "SKU-123",
    "amount": 29.99,
    "currency": "USD"
])
```

### Manual Spans

```swift
let span = JustAnalytics.startSpan(operation: "api.call", description: "Fetch user profile")
// ... perform work ...
span?.finish(status: .ok)
```

### Global Tags

```swift
JustAnalytics.setTag(key: "app_variant", value: "premium")
JustAnalytics.removeTag(key: "app_variant")
```

## Automatic Instrumentation

The SDK automatically captures:

| Feature | Default | Description |
|---------|---------|-------------|
| **Crash Reporting** | Enabled | POSIX signals (SIGABRT, SIGSEGV, etc.) and NSException handler |
| **Network Requests** | Enabled | URLSession requests with traceparent header injection |
| **Screen Tracking** | Enabled | UIViewController viewDidAppear/viewDidDisappear swizzling |
| **App Lifecycle** | Enabled | Foreground/background/terminate events with auto-flush |
| **App Start Time** | Enabled | Cold start measurement from process creation |

Disable any feature via options:

```swift
JustAnalytics.start(options: JustAnalyticsOptions(
    siteId: "...",
    apiKey: "...",
    enableCrashReporting: false,
    enableNetworkInstrumentation: false,
    enableAutoScreenTracking: false,
    enableAppStartTracking: false
))
```

## Configuration

| Option | Default | Description |
|--------|---------|-------------|
| `siteId` | Required | Your site identifier |
| `apiKey` | Required | API key (starts with `ja_sk_`) |
| `environment` | `"production"` | Environment name |
| `release` | `"1.0.0"` | App version string |
| `apiURL` | `https://justanalytics.app` | API base URL |
| `maxBatchSize` | `20` | Events per batch before flush |
| `flushInterval` | `30` | Seconds between auto-flushes |
| `respectLowPowerMode` | `true` | Reduce flushes in low-power mode |
| `maxQueueSize` | `1000` | Max events stored on disk |
| `debug` | `false` | Enable console debug logging |

## Wire Protocol

The SDK sends events to:

```
POST /api/ingest/spans   — trace spans
POST /api/ingest/errors  — error events
POST /api/ingest/logs    — log entries

Headers:
  Authorization: Bearer ja_sk_...
  Content-Type: application/json
  X-Site-ID: <siteId>
  User-Agent: justanalytics-ios/1.0.0
```

All payloads include `source: "mobile"` and `platform: "ios"`.

## Distributed Tracing

The SDK injects W3C `traceparent` headers into all outgoing HTTP requests, enabling end-to-end trace correlation between your iOS app and server-side JustAnalytics SDKs.

## License

MIT
