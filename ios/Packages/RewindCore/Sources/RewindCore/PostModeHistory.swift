import Foundation

/// Post mode minutes per day over a range, for the Stats card.
public struct PostModeHistory: Equatable, Sendable {
    public struct Day: Equatable, Sendable {
        public var date: Date
        public var minutes: Int
    }

    /// Oldest first; the last one is today.
    public var days: [Day]
    public var totalMinutes: Int { days.reduce(0) { $0 + $1.minutes } }
    public var daysWithout: Int { days.filter { $0.minutes == 0 }.count }

    /// `todaySeconds` replaces today's stored time, so a session still running is included.
    public init(usage: BrowserUsage, todaySeconds: TimeInterval? = nil, range: StatsSummary.Range,
                now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        days = (0..<range.rawValue).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let seconds = (offset == 0 ? todaySeconds : nil)
                ?? usage.days[ViewStats.dayKey(for: date, calendar: calendar)]?.values.reduce(0, +) ?? 0
            return Day(date: date, minutes: Int(seconds / 60))
        }
    }
}
