import Foundation
import ManagedSettings
import RewindCore
import UserNotifications

/// Handles the buttons on the shield screen.
///
/// The primary button opens Social Rewind on that platform. Where iOS supports it, it answers with
/// `openParentalControlsApp`, which opens this app directly; a `ShieldHandoff` in the App Group
/// tells the app which platform. It always posts a local notification that deep-links into Social
/// Rewind too: the only route on iOS versions without that response, and a backup if the system
/// doesn't open the app. The app removes the notification when the handoff arrives.
/// UNVERIFIED (roadmap spike 0.4, ADR 0009): which iOS versions accept the response and open the
/// app for an `.individual` authorization; that extension-posted notifications are delivered
/// reliably; and that this extension lives long enough for `add` to finish.
final class ShieldActionExtension: ShieldActionDelegate {
    /// `ShieldActionResponse.openParentalControlsApp`, documented by Apple but not in the iOS 26.2
    /// SDK's Swift interface, so it can't be named here. nil on iOS versions that don't know it.
    /// Swap in the named case once the project builds with an SDK that has it.
    static var openApp: ShieldActionResponse? { ShieldActionResponse(rawValue: 3) }

    override func handle(action: ShieldAction,
                         for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            // nil if the token isn't in any saved selection; still open the app.
            let platform = SharedStore().platform(for: application)
            // Callback API instead of async/await: Swift 6 rejects sending the
            // non-Sendable completion handler into a Task.
            nonisolated(unsafe) let done = completionHandler
            // The raw value crosses into the callback: ShieldActionResponse isn't Sendable.
            let openRaw = Self.openApp?.rawValue
            if openRaw != nil { SharedStore().shieldHandoff = ShieldHandoff(platform: platform) }
            UNUserNotificationCenter.current().add(Self.openRequest(for: platform)) { _ in
                done(openRaw.flatMap(ShieldActionResponse.init(rawValue:)) ?? .close)
            }
        case .secondaryButtonPressed:
            completionHandler(.close)
        @unknown default:
            completionHandler(.close)
        }
    }

    override func handle(action: ShieldAction,
                         for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(.close)
    }

    override func handle(action: ShieldAction,
                         for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(.close)
    }

    private static func openRequest(for platform: Platform?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        if let platform {
            content.title = "Open \(platform.displayName)"
            content.body = "Tap to open \(platform.displayName) in Social Rewind."
            content.userInfo = [NotificationKeys.url: DeepLink.open(platform).url.absoluteString]
        } else {
            content.title = "Open Social Rewind"
            content.body = "Tap to continue in Social Rewind."
            content.userInfo = [NotificationKeys.url: "\(DeepLink.scheme)://"]
        }
        content.categoryIdentifier = NotificationKeys.openCategory
        content.interruptionLevel = .active // .timeSensitive would need an extra entitlement

        return UNNotificationRequest(identifier: NotificationKeys.openIdentifier(for: platform),
                                     content: content,
                                     trigger: nil) // deliver now
    }
}
