import Foundation

/// The shield's "Open in Social Rewind" button asks the system to open this app
/// (`ShieldActionResponse.openParentalControlsApp`), which carries no context. So the ShieldAction
/// extension first records which platform the shield was for, and the app picks that up when it
/// becomes active. The record expires quickly, so a stale one never opens a platform on some
/// later, unrelated launch.
public struct ShieldHandoff: Codable, Sendable, Equatable {
    /// Long enough for the system to open the app; short enough to be about this tap only.
    public static let lifetime: TimeInterval = 30

    public enum Intent: String, Codable, Sendable {
        /// The primary button: open the platform's filtered browser.
        case openBrowser
        /// The secondary button: start post mode (the app shows the countdown first).
        case postMode
        /// The secondary button during a focus session: ask for the PIN and take a break.
        case focusBreak
    }

    /// nil when the shielded token isn't in any saved selection: just open the app.
    public var platform: Platform?
    public var intent: Intent
    public var createdAt: Date

    public init(platform: Platform?, intent: Intent = .openBrowser, createdAt: Date = .now) {
        self.platform = platform
        self.intent = intent
        self.createdAt = createdAt
    }

    // A handoff written by an older extension has no intent.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        platform = try c.decodeIfPresent(Platform.self, forKey: .platform)
        intent = try c.decodeIfPresent(Intent.self, forKey: .intent) ?? .openBrowser
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }

    /// Whether this handoff still belongs to the tap that made it. A record from the future (clock
    /// change) doesn't count.
    public func isFresh(at now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(createdAt)
        return age >= 0 && age <= Self.lifetime
    }
}
