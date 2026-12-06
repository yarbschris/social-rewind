import Foundation

/// Time spent in each platform's filtered browser, per day. On-device only.
public struct BrowserUsage: Codable, Sendable, Equatable {
    /// `ViewStats.dayKey` → platform rawValue → seconds.
    public private(set) var days: [String: [String: TimeInterval]] = [:]

    public init() {}

    /// Adds the time from `start` to `end`, split at midnight so each day gets its own part.
    public mutating func add(platform: Platform, from start: Date, to end: Date, calendar: Calendar = .current) {
        var cursor = start
        while cursor < end {
            let nextMidnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: cursor)) ?? end
            let partEnd = min(end, nextMidnight)
            let key = ViewStats.dayKey(for: cursor, calendar: calendar)
            days[key, default: [:]][platform.rawValue, default: 0] += partEnd.timeIntervalSince(cursor)
            cursor = partEnd
        }
    }

    public func seconds(platform: Platform, on date: Date = .now, calendar: Calendar = .current) -> TimeInterval {
        days[ViewStats.dayKey(for: date, calendar: calendar)]?[platform.rawValue] ?? 0
    }

    /// Drops days older than `keepingDays` before `now`. 60, like post counts, so Stats can chart
    /// a month and compare it with the one before.
    public mutating func prune(keepingDays: Int = 60, now: Date = .now, calendar: Calendar = .current) {
        guard let cutoff = calendar.date(byAdding: .day, value: -keepingDays, to: now) else { return }
        let cutoffKey = ViewStats.dayKey(for: cutoff, calendar: calendar)
        days = days.filter { $0.key >= cutoffKey }
    }
}

/// Whether a platform's filtered browser may be used right now. Enforced in the app: Screen Time
/// can't tell Instagram time in Social Rewind apart from the rest of the app (plan, ADR 0013).
public enum BrowserAccess: Equatable, Sendable {
    /// Open. `remaining` is the time left today under the daily limit, nil without one.
    case open(remaining: TimeInterval?)
    /// The daily limit is used up until `until` (the next midnight).
    case limitReached(until: Date)
    /// A focus session (`name`, e.g. "Work"), until `until`.
    case focus(name: String, until: Date)

    public var isOpen: Bool {
        if case .open = self { return true }
        return false
    }

    /// `usedToday` includes the visit in progress. `focus` is the focus session keeping the view
    /// closed (none during a break).
    public static func evaluate(dailyLimitMinutes: Int, usedToday: TimeInterval, focus: FocusSettings.Session? = nil,
                                at now: Date, calendar: Calendar = .current) -> BrowserAccess {
        if let focus { return .focus(name: focus.label, until: focus.end) }
        guard dailyLimitMinutes > 0 else { return .open(remaining: nil) }
        let remaining = TimeInterval(dailyLimitMinutes * 60) - usedToday
        if remaining > 0 { return .open(remaining: remaining) }
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return .limitReached(until: midnight)
    }
}
