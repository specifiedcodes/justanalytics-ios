/// @file ViewControllerTracking.swift
/// @description UIViewController method swizzling for automatic screen tracking.
///
/// Implements Story 084 - iOS Swift SDK
///
/// Swizzles `viewDidAppear(_:)` and `viewDidDisappear(_:)` on `UIViewController`
/// to automatically track screen transitions as spans.

#if canImport(UIKit) && !targetEnvironment(macCatalyst)
import UIKit

/// Automatic UIViewController screen tracking via method swizzling.
///
/// When installed, every `UIViewController.viewDidAppear` call generates
/// a `ui.screen` span with the view controller's class name.
public enum ViewControllerTracking {
    /// Whether swizzling has been applied.
    private(set) static var isInstalled = false

    /// Weak reference to the client.
    private static weak var client: Client?

    /// Active screen spans keyed by view controller object identifier.
    private static var activeSpans: [ObjectIdentifier: Span] = [:]
    private static let lock = NSLock()

    /// Installs UIViewController swizzling.
    ///
    /// - Parameter client: The JustAnalytics client for span capture.
    static func install(client: Client) {
        guard !isInstalled else { return }
        isInstalled = true
        self.client = client

        swizzleViewDidAppear()
        swizzleViewDidDisappear()
    }

    /// Returns a human-readable screen name from a view controller.
    ///
    /// - Parameter viewController: The view controller.
    /// - Returns: A clean screen name string.
    static func screenName(for viewController: UIViewController) -> String {
        // Use the title if set
        if let title = viewController.title, !title.isEmpty {
            return title
        }

        // Otherwise use class name, stripping "ViewController" suffix
        var name = String(describing: type(of: viewController))
        if name.hasSuffix("ViewController") {
            name = String(name.dropLast("ViewController".count))
        }
        if name.hasSuffix("Controller") {
            name = String(name.dropLast("Controller".count))
        }
        if name.isEmpty {
            name = String(describing: type(of: viewController))
        }
        return name
    }

    /// Determines whether a view controller should be tracked.
    ///
    /// Filters out system/container view controllers that aren't meaningful screens.
    ///
    /// - Parameter viewController: The view controller to check.
    /// - Returns: `true` if this view controller represents a trackable screen.
    static func shouldTrack(_ viewController: UIViewController) -> Bool {
        // Skip container controllers
        if viewController is UINavigationController { return false }
        if viewController is UITabBarController { return false }
        if viewController is UISplitViewController { return false }
        if viewController is UIPageViewController { return false }

        // Skip system controllers
        let className = String(describing: type(of: viewController))
        let systemPrefixes = [
            "UI", "_UI", "AVPlayerView", "SFSafariView",
            "MFMail", "MFMessage", "QLPreview"
        ]
        for prefix in systemPrefixes {
            if className.hasPrefix(prefix) && className != String(describing: type(of: viewController)) {
                // Only skip if it's genuinely a system class, not a user subclass
                let bundle = Bundle(for: type(of: viewController))
                if bundle != Bundle.main {
                    return false
                }
            }
        }

        return true
    }

    // MARK: - Swizzling

    private static func swizzleViewDidAppear() {
        let originalSelector = #selector(UIViewController.viewDidAppear(_:))
        let swizzledSelector = #selector(UIViewController.ja_viewDidAppear(_:))

        guard let originalMethod = class_getInstanceMethod(UIViewController.self, originalSelector),
              let swizzledMethod = class_getInstanceMethod(UIViewController.self, swizzledSelector) else {
            return
        }

        method_exchangeImplementations(originalMethod, swizzledMethod)
    }

    private static func swizzleViewDidDisappear() {
        let originalSelector = #selector(UIViewController.viewDidDisappear(_:))
        let swizzledSelector = #selector(UIViewController.ja_viewDidDisappear(_:))

        guard let originalMethod = class_getInstanceMethod(UIViewController.self, originalSelector),
              let swizzledMethod = class_getInstanceMethod(UIViewController.self, swizzledSelector) else {
            return
        }

        method_exchangeImplementations(originalMethod, swizzledMethod)
    }

    /// Records a screen appear event.
    static func handleViewDidAppear(_ viewController: UIViewController) {
        guard shouldTrack(viewController) else { return }
        guard let client = client else { return }

        let name = screenName(for: viewController)
        let span = client.startSpan(operation: "ui.screen", description: name)
        span.setTag(key: "screen.name", value: name)
        span.setTag(key: "screen.class", value: String(describing: type(of: viewController)))

        let key = ObjectIdentifier(viewController)
        lock.lock()
        activeSpans[key] = span
        lock.unlock()
    }

    /// Records a screen disappear event and finishes the span.
    static func handleViewDidDisappear(_ viewController: UIViewController) {
        let key = ObjectIdentifier(viewController)
        lock.lock()
        let span = activeSpans.removeValue(forKey: key)
        lock.unlock()

        span?.finish(status: .ok)
    }
}

// MARK: - UIViewController Swizzled Methods

extension UIViewController {
    /// Swizzled `viewDidAppear` implementation.
    @objc func ja_viewDidAppear(_ animated: Bool) {
        // Call original (which is now ja_viewDidAppear due to swizzling)
        ja_viewDidAppear(animated)
        ViewControllerTracking.handleViewDidAppear(self)
    }

    /// Swizzled `viewDidDisappear` implementation.
    @objc func ja_viewDidDisappear(_ animated: Bool) {
        // Call original
        ja_viewDidDisappear(animated)
        ViewControllerTracking.handleViewDidDisappear(self)
    }
}
#endif
