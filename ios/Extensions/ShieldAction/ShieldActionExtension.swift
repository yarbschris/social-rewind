import Foundation
import ManagedSettings
import RewindCore
import UserNotifications

/// Handles the buttons on the shield screen.
///
/// The secondary button starts post mode when it's on (the shield then labels it "Use Instagram for
/// 15 min"): it opens Social Rewind with a `.postMode` handoff, and the app runs the countdown before
/// unlocking. Otherwise it closes the shield.
///
/// The primary button opens Social Rewind on that platform. Where iOS supports it, it answers with
/// `openParentalControlsApp`, which opens this app directly (confirmed on device, ADR 0009); a
/// `ShieldHandoff` in the App Group tells the app which platform. On iOS versions without that
/// response, it posts a local notification that deep-links into Social Rewind instead.
/// UNVERIFIED (roadmap spike 0.4): which iOS versions lack the response; that extension-posted
/// notifications are delivered reliably; and that this extension lives long enough for `add` to finish.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction,
                         for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        let store = SharedStore()
        handle(action, platform: store.platform(for: application), store: store, completionHandler: completionHandler)
    }

    /// A picked website (instagram.com in Safari) gets the same buttons as the app.
    override func handle(action: ShieldAction,
                         for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        let store = SharedStore()
        handle(action, platform: store.platform(for: webDomain), store: store, completionHandler: completionHandler)
    }

    /// `platform` is nil when the token isn't in any saved selection: the primary button still opens the app.
    private func handle(_ action: ShieldAction, platform: Platform?, store: SharedStore,
                        completionHandler: @escaping (ShieldActionResponse) -> Void) {
        let policy = ShieldState.policy(from: store)
        let now = Date.now
        // During a focus session the buttons are Close and Take a break, decided now rather than
        // from the label, which may be out of date. On a break, a platform's shield still offers
        // its filtered view (the normal buttons below), since that's open.
        if policy.focusSession(at: now) != nil, !(platform != nil && policy.activeBreak(at: now) != nil) {
            if action == .secondaryButtonPressed, store.settingsPin != nil, policy.canStartBreak(at: now),
               let open = ShieldState.openAppResponse {
                store.shieldHandoff = ShieldHandoff(platform: platform, intent: .focusBreak)
                completionHandler(open)
            } else {
                completionHandler(.close)
            }
            return
        }
        switch action {
        case .primaryButtonPressed:
            if let open = ShieldState.openAppResponse {
                store.shieldHandoff = ShieldHandoff(platform: platform)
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
            if let platform, let open = ShieldState.openAppResponse,
               ShieldState.policy(from: store).canStartPostMode(for: platform, at: .now) {
                store.shieldHandoff = ShieldHandoff(platform: platform, intent: .postMode)
                completionHandler(open)
            } else {
                completionHandler(.close)
            }
        @unknown default:
            completionHandler(.close)
        }
    }

    /// An app shielded through a category a focus schedule picked.
    override func handle(action: ShieldAction,
                         for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        let store = SharedStore()
        guard ShieldState.policy(from: store).focusSession(at: .now) != nil else { return completionHandler(.close) }
        handle(action, platform: nil, store: store, completionHandler: completionHandler)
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
