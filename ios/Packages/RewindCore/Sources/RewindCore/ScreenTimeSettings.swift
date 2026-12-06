import Foundation

/// One platform's Screen Time settings. The native app stays locked except during these.
/// Kept as one value so a family administrator could later set it as a unit.
public struct PlatformScreenTime: Codable, Sendable, Equatable {
    /// Most unlock windows a platform can have, so the Screen Time activities stay under the
    /// system's limit (`ActivityPlan.maxRepeating`).
    public static let maxUnlockWindows = 3

    /// When the native app is unlocked. Empty = locked all the time.
    public var unlockWindows: [WeeklyWindow]
    public var postMode: PostModeSettings
    /// Minutes a day in this platform's filtered browser. 0 = no limit. Enforced in the app, so it
    /// works without Screen Time.
    public var dailyLimitMinutes: Int

    /// The daily limits offered, in minutes (0 = off).
    public static let dailyLimits = [0, 15, 30, 45, 60, 90, 120, 180]

    public init(unlockWindows: [WeeklyWindow] = [], postMode: PostModeSettings = PostModeSettings(),
                dailyLimitMinutes: Int = 0) {
        self.unlockWindows = unlockWindows
        self.postMode = postMode
        self.dailyLimitMinutes = dailyLimitMinutes
    }

    // Missing keys fall back to defaults, so settings saved by an older build still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unlockWindows = try c.decodeIfPresent([WeeklyWindow].self, forKey: .unlockWindows) ?? []
        postMode = try c.decodeIfPresent(PostModeSettings.self, forKey: .postMode) ?? PostModeSettings()
        dailyLimitMinutes = try c.decodeIfPresent(Int.self, forKey: .dailyLimitMinutes) ?? 0
    }
}

/// Sleep mode: a nightly window when every picked app *and* Social Rewind's filtered browser are
/// locked. Unlock windows and post mode don't apply during it. One schedule for all platforms.
public struct SleepSettings: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var window: WeeklyWindow

    public static let defaultWindow = WeeklyWindow(id: UUID(uuidString: "5EE9D1A0-0000-4000-8000-000000000000")!,
                                                   start: TimeOfDay(hour: 22, minute: 30),
                                                   end: TimeOfDay(hour: 7, minute: 0))

    public init(enabled: Bool = false, window: WeeklyWindow = SleepSettings.defaultWindow) {
        self.enabled = enabled
        self.window = window
    }

    /// The sleep period containing `now`, if sleep mode is on and it's that time.
    public func interval(containing now: Date, calendar: Calendar) -> DateInterval? {
        enabled ? window.interval(containing: now, calendar: calendar) : nil
    }

    /// The minutes of the week it covers (none when off).
    public var minutesOfWeek: IndexSet { enabled ? window.minutesOfWeek : IndexSet() }
}

/// Post mode: open the real app for a set time, after a countdown. Off by default.
public struct PostModeSettings: Codable, Sendable, Equatable {
    /// The time limits offered, in minutes.
    public static let durations = [5, 10, 15, 20, 30, 45, 60]
    /// The countdown before the app unlocks.
    public static let countdownSeconds = 10

    /// The daily allowances offered, in minutes (0 = off).
    public static let dailyAllowances = [0, 15, 30, 45, 60, 90, 120]

    public var enabled: Bool
    /// How long a session lasts, in minutes.
    public var minutes: Int
    /// Most post-mode minutes a day, all sessions together. 0 = no allowance. A session started
    /// near it is shortened to what's left.
    public var dailyAllowanceMinutes: Int

    public init(enabled: Bool = false, minutes: Int = 15, dailyAllowanceMinutes: Int = 0) {
        self.enabled = enabled
        self.minutes = minutes
        self.dailyAllowanceMinutes = dailyAllowanceMinutes
    }

    // Missing keys fall back to defaults, so settings saved by an older build still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 15
        dailyAllowanceMinutes = try c.decodeIfPresent(Int.self, forKey: .dailyAllowanceMinutes) ?? 0
    }
}

/// How post mode's Screen Time activities are laid out.
///
/// Screen Time intervals must last at least 15 minutes. Every interval here lasts 16, a minute of
/// margin, as the sign-in unlock's does. For a shorter session the main interval starts in the past
/// so it still lasts 16 minutes and ends on time. Screen Time accepts a start in the past: a 5-minute
/// session re-locked at 5 minutes on device (2026-12-02). A second interval, from now for 16 minutes,
/// stays as a safety net and re-locks the app at the latest then.
public struct PostModeSchedule: Equatable, Sendable {
    public static let minimumInterval: TimeInterval = 16 * 60

    public var end: Date
    /// The interval that ends exactly at `end`.
    public var main: DateInterval
    /// A 16-minute interval from now, for sessions shorter than that. nil otherwise.
    public var backup: DateInterval?

    public init(start now: Date, minutes: Int) {
        let length = TimeInterval(max(minutes, 1) * 60)
        end = now.addingTimeInterval(length)
        if length >= Self.minimumInterval {
            main = DateInterval(start: now, end: end)
            backup = nil
        } else {
            main = DateInterval(start: end.addingTimeInterval(-Self.minimumInterval), end: end)
            backup = DateInterval(start: now, duration: Self.minimumInterval)
        }
    }

    public static let activityPrefix = "post."
    public static let backupActivityPrefix = "postbackup."

    public static func activity(for platform: Platform) -> String { activityPrefix + platform.rawValue }
    public static func backupActivity(for platform: Platform) -> String { backupActivityPrefix + platform.rawValue }
}
