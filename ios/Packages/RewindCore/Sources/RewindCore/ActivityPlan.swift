import Foundation

/// A repeating Screen Time activity: its start and end wake the DeviceActivityMonitor extension,
/// which re-evaluates the shield. The app turns these into `DeviceActivitySchedule`s.
public struct RepeatingActivity: Equatable, Sendable {
    public var name: String
    /// Hour and minute, plus a weekday when it only runs on some days.
    public var start: DateComponents
    public var end: DateComponents
}

/// The repeating activities Social Rewind's schedules need. Pure, so the names and the count can
/// be tested without Screen Time.
public enum ActivityPlan {
    public static let windowPrefix = "window."
    public static let sleepPrefix = "sleep"
    /// Prefixes of the activities `repeating` produces. Syncing stops every activity with one of
    /// these before starting the new set.
    public static let repeatingPrefixes = [windowPrefix, sleepPrefix + "."]

    /// Screen Time reportedly monitors about 20 activities at most. Leave room for one-off ones
    /// (sign-in and post mode).
    public static let maxRepeating = 16

    /// `platforms`: those with a picked app (others can't be shielded, so need no activities).
    public static func repeating(screenTime: [Platform: PlatformScreenTime], sleep: SleepSettings = SleepSettings(),
                                 platforms: Set<Platform>) -> [RepeatingActivity] {
        var result: [RepeatingActivity] = []
        if sleep.enabled, sleep.window.isValid, !platforms.isEmpty {
            result += activities(for: sleep.window, name: sleepPrefix)
        }
        for platform in Platform.allCases where platforms.contains(platform) {
            let windows = screenTime[platform]?.unlockWindows ?? []
            for (index, window) in windows.enumerated() where window.isValid {
                result += activities(for: window, name: "\(windowPrefix)\(platform.rawValue).\(index)")
            }
        }
        return result
    }

    /// One daily activity for an every-day window, otherwise one per weekday.
    static func activities(for window: WeeklyWindow, name: String) -> [RepeatingActivity] {
        if window.isEveryDay {
            return [RepeatingActivity(name: "\(name).daily",
                                      start: DateComponents(hour: window.start.hour, minute: window.start.minute),
                                      end: DateComponents(hour: window.end.hour, minute: window.end.minute))]
        }
        return window.weekdays.filter { WeeklyWindow.everyDay.contains($0) }.sorted().map { weekday in
            let endWeekday = window.crossesMidnight ? weekday % 7 + 1 : weekday
            return RepeatingActivity(name: "\(name).\(weekday)",
                                     start: DateComponents(hour: window.start.hour, minute: window.start.minute, weekday: weekday),
                                     end: DateComponents(hour: window.end.hour, minute: window.end.minute, weekday: endWeekday))
        }
    }
}
