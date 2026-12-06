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
///
/// An activity only wakes the DeviceActivityMonitor extension, which re-evaluates `LockPolicy` from
/// the saved state; which activity fired doesn't matter. So an extra wake-up on a day a schedule
/// doesn't run changes nothing, and every window can use one **daily** activity at its start and
/// end times, whatever its weekdays. Windows with the same times share one. A Mon–Fri 9–5 schedule
/// takes one slot instead of five.
public enum ActivityPlan {
    public static let timePrefix = "time."
    /// Prefixes of the activities `repeating` produces, and of the ones earlier builds produced
    /// (`window.`, `sleep.`), so syncing stops those too.
    public static let repeatingPrefixes = [timePrefix, "window.", "sleep."]

    /// Screen Time reportedly monitors about 20 activities at most. Leave room for one-off ones
    /// (sign-in, post mode and a focus break).
    public static let maxRepeating = 16

    /// `platforms`: those with a picked app. Unlock windows of other platforms can't change
    /// anything, so they need no activities. Focus schedules always do: they can lock extra apps.
    public static func repeating(screenTime: [Platform: PlatformScreenTime], focus: FocusSettings = FocusSettings(),
                                 platforms: Set<Platform>) -> [RepeatingActivity] {
        var windows = focus.schedules.filter(\.enabled).map(\.window)
        for platform in Platform.allCases where platforms.contains(platform) {
            windows += screenTime[platform]?.unlockWindows ?? []
        }
        var seen = Set<String>()
        var result: [RepeatingActivity] = []
        for window in windows where window.isValid {
            let activity = daily(window)
            if seen.insert(activity.name).inserted { result.append(activity) }
        }
        return result
    }

    /// One daily activity at the window's start and end times, named after them ("time.0900-1700").
    static func daily(_ window: WeeklyWindow) -> RepeatingActivity {
        func hhmm(_ t: TimeOfDay) -> String { String(format: "%02d%02d", t.hour, t.minute) }
        let name = timePrefix + hhmm(window.start) + "-" + hhmm(window.end)
        return RepeatingActivity(name: name,
                                 start: DateComponents(hour: window.start.hour, minute: window.start.minute),
                                 end: DateComponents(hour: window.end.hour, minute: window.end.minute))
    }
}
