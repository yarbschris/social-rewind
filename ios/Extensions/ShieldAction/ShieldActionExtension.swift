import Foundation
import ManagedSettings
import RewindCore
import UserNotifications

/// Handles the buttons on the shield screen.
///
/// The primary button opens Social Rewind on that platform. Where iOS supports it, it answers with
/// `openParentalControlsApp`, which opens this app directly (confirmed on device, ADR 0009); a
/// `ShieldHandoff` in the App Group tells the app which platform. On iOS versions without that
/// response, it posts a local notification that deep-links into Social Rewind instead.
/// UNVERIFIED (roadmap spike 0.4): which iOS versions lack the response; that extension-posted
/// notifications are delivered reliably; and that this extension lives long enough for `add` to finish.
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
            if let open = Self.openApp {
                SharedStore().shieldHandoff = ShieldHandoff(platform: platform)
                completionHandler(open)
                return
            }
            // Callback API instead of async/await: Swift 6 rejects sending the
            // non-Sendable completion handler into a Task.
            nonisolated(unsafe) let done = completionHandler
            UNUserNotificationCenter.current().add(Self.openRequest(for: platform)) { _ in
                done(.close)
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

        return UNNotificationRequest(identifier: "open-\(platform?.rawValue ?? "app")",
                                     content: content,
                                     trigger: nil) // deliver now
    }
}
