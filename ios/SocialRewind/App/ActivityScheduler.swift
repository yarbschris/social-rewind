import DeviceActivity
import Foundation
import RewindCore

/// Starts and stops the Screen Time activities whose starts and ends wake the
/// DeviceActivityMonitor extension, which then re-evaluates the shield (`ShieldState.apply`).
enum ActivityScheduler {
    /// A one-off interval from `start` to `end`, in the current time zone. Screen Time rejects
    /// intervals shorter than 15 minutes.
    static func startOneOff(_ name: String, from start: Date, to end: Date, calendar: Calendar = .current) throws {
        guard BuildFeatures.screenTime else { return }
        let parts: Set<Calendar.Component> = [.hour, .minute, .second]
        let schedule = DeviceActivitySchedule(intervalStart: calendar.dateComponents(parts, from: start),
                                              intervalEnd: calendar.dateComponents(parts, from: end),
                                              repeats: false)
        try DeviceActivityCenter().startMonitoring(DeviceActivityName(name), during: schedule)
    }

    /// Replaces every monitored activity whose name starts with one of `prefixes` with `activities`.
    /// Returns the errors from activities that couldn't start (e.g. too many).
    @discardableResult
    static func sync(_ activities: [RepeatingActivity], replacing prefixes: [String]) -> [Error] {
        guard BuildFeatures.screenTime else { return [] }
        stop(monitored.filter { name in prefixes.contains { name.hasPrefix($0) } })
        var errors: [Error] = []
        for activity in activities {
            let schedule = DeviceActivitySchedule(intervalStart: activity.start, intervalEnd: activity.end, repeats: true)
            do {
                try DeviceActivityCenter().startMonitoring(DeviceActivityName(activity.name), during: schedule)
            } catch {
                errors.append(error)
            }
        }
        return errors
    }

    /// Whether the monitored activities with these prefixes are exactly `activities` (by name).
    static func isInSync(_ activities: [RepeatingActivity], prefixes: [String]) -> Bool {
        let current = Set(monitored.filter { name in prefixes.contains { name.hasPrefix($0) } })
        return current == Set(activities.map(\.name))
    }

    static func stop(_ names: [String]) {
        guard BuildFeatures.screenTime, !names.isEmpty else { return }
        DeviceActivityCenter().stopMonitoring(names.map { DeviceActivityName($0) })
    }

    /// Names of the activities being monitored now.
    static var monitored: [String] {
        guard BuildFeatures.screenTime else { return [] }
        return DeviceActivityCenter().activities.map(\.rawValue)
    }
}
