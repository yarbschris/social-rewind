import Foundation
import UserNotifications

/// "1 minute left" and "locked again" notifications for a focus break. Scheduled by the app when
/// the break starts, so they don't depend on the Screen Time extension.
enum FocusBreakNotifications {
    private static let warningID = "focusbreak.warning"
    private static let endedID = "focusbreak.ended"

    static func schedule(name: String, end: Date, now: Date) {
        let center = UNUserNotificationCenter.current()
        cancel()
        let untilEnd = end.timeIntervalSince(now)
        if untilEnd > 90 {
            center.add(request(id: warningID, after: untilEnd - 60,
                               title: "1 minute left",
                               body: "Your break ends in a minute, and \(name) locks everything again."))
        }
        center.add(request(id: endedID, after: untilEnd,
                           title: "Break over",
                           body: "\(name) has locked everything again."))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [warningID, endedID])
    }

    private static func request(id: String, after seconds: TimeInterval, title: String, body: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1), repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
