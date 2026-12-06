import Foundation
import RewindCore
import UserNotifications

/// "1 minute left" and "locked again" notifications for a post-mode session. Scheduled by the app
/// when the session starts, so they don't depend on the Screen Time extension.
enum PostModeNotifications {
    static func schedule(for platform: Platform, minutes: Int, end: Date, now: Date) {
        let center = UNUserNotificationCenter.current()
        cancel(for: platform)
        let untilEnd = end.timeIntervalSince(now)
        if minutes > 1 {
            center.add(request(id: warningID(platform), after: untilEnd - 60,
                               title: "1 minute left",
                               body: "The \(platform.displayName) app locks again in a minute."))
        }
        center.add(request(id: endedID(platform), after: untilEnd,
                           title: "\(platform.displayName) is locked again",
                           body: "Post mode has ended. You can still open \(platform.displayName) in Social Rewind."))
    }

    static func cancel(for platform: Platform) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [warningID(platform), endedID(platform)])
    }

    private static func warningID(_ platform: Platform) -> String { "postmode.\(platform.rawValue).warning" }
    private static func endedID(_ platform: Platform) -> String { "postmode.\(platform.rawValue).ended" }

    private static func request(id: String, after seconds: TimeInterval, title: String, body: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1), repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
