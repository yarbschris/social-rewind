import Foundation

/// One platform's Screen Time settings. The native app stays locked except during these.
/// Kept as one value so a family administrator could later set it as a unit.
public struct PlatformScreenTime: Codable, Sendable, Equatable {
    /// Most unlock windows a platform can have, so the Screen Time activities stay under the
    /// system's limit (`ActivityPlan.maxRepeating`).
    public static let maxUnlockWindows = 3

    /// When the native app is unlocked. Empty = locked all the time.
    public var unlockWindows: [WeeklyWindow]

    public init(unlockWindows: [WeeklyWindow] = []) {
        self.unlockWindows = unlockWindows
    }

    // Missing keys fall back to defaults, so settings saved by an older build still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unlockWindows = try c.decodeIfPresent([WeeklyWindow].self, forKey: .unlockWindows) ?? []
    }
}
