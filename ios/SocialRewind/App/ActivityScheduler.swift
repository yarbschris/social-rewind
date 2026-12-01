import DeviceActivity
import Foundation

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
