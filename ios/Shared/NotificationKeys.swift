import Foundation
import RewindCore

/// userInfo keys shared by the ShieldAction extension (sender) and the app (receiver).
enum NotificationKeys {
    static let url = "url"
    static let openCategory = "app.socialrewind.open"

    /// The shield's "open" notification, one per platform (nil: the app itself).
    static func openIdentifier(for platform: Platform?) -> String { "open-\(platform?.rawValue ?? "app")" }
}
