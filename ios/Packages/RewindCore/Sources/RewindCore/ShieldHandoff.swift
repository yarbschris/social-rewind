import Foundation

/// The shield's "Open in Social Rewind" button asks the system to open this app
/// (`ShieldActionResponse.openParentalControlsApp`), which carries no context. So the ShieldAction
/// extension first records which platform the shield was for, and the app picks that up when it
/// becomes active. The record expires quickly, so a stale one never opens a platform on some
/// later, unrelated launch.
public struct ShieldHandoff: Codable, Sendable, Equatable {
    /// Long enough for the system to open the app; short enough to be about this tap only.
    public static let lifetime: TimeInterval = 30

    /// nil when the shielded token isn't in any saved selection: just open the app.
    public var platform: Platform?
    public var createdAt: Date

    public init(platform: Platform?, createdAt: Date = .now) {
        self.platform = platform
        self.createdAt = createdAt
    }

    /// Whether this handoff still belongs to the tap that made it. A record from the future (clock
    /// change) doesn't count.
    public func isFresh(at now: Date = .now) -> Bool {
        let age = now.timeIntervalSince(createdAt)
        return age >= 0 && age <= Self.lifetime
    }
}
