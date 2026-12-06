import DeviceActivity
import Foundation

/// Wakes at the start and end of every Social Rewind activity (sign-in backstops, and later unlock
/// windows, post mode and sleep) and re-evaluates the shield from what's saved in the App Group.
/// Which activity fired doesn't matter: `LockPolicy` decides from the time and the saved state, so a
/// missed or late event can't leave the wrong apps shielded.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    /// Evaluated a little after the event, in case the system wakes us a moment before an interval's
    /// exact boundary.
    private static let slack: TimeInterval = 5

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        ShieldState.apply(at: .now.addingTimeInterval(Self.slack))
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        ShieldState.apply(at: .now.addingTimeInterval(Self.slack))
    }
}
