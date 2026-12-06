import Foundation

/// A wall-clock time, without a date or time zone.
public struct TimeOfDay: Codable, Sendable, Hashable, Comparable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    /// Minutes since midnight.
    public var minutes: Int { hour * 60 + minute }

    public static func < (a: TimeOfDay, b: TimeOfDay) -> Bool { a.minutes < b.minutes }

    /// This time on `day`'s date, in the calendar's time zone. A time skipped by a daylight-saving
    /// change resolves to the next time that exists.
    public func date(on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }
}

/// A repeating stretch of time: from `start` to `end` on the chosen weekdays. An end at or before
/// the start means the window runs past midnight into the next day (22:30–07:00). Weekdays are the
/// days the window *starts* on.
public struct WeeklyWindow: Codable, Sendable, Hashable, Identifiable {
    /// Screen Time intervals must be at least 15 minutes long.
    public static let minimumMinutes = 15
    public static let everyDay: Set<Int> = Set(1...7)
    static let minutesPerDay = 24 * 60
    static let minutesPerWeek = 7 * minutesPerDay

    public var id: UUID
    public var start: TimeOfDay
    public var end: TimeOfDay
    /// Calendar weekdays, 1 = Sunday … 7 = Saturday.
    public var weekdays: Set<Int>

    public init(id: UUID = UUID(), start: TimeOfDay, end: TimeOfDay, weekdays: Set<Int> = WeeklyWindow.everyDay) {
        self.id = id
        self.start = start
        self.end = end
        self.weekdays = weekdays
    }

    public var crossesMidnight: Bool { end <= start }

    public var durationMinutes: Int {
        crossesMidnight ? Self.minutesPerDay - start.minutes + end.minutes : end.minutes - start.minutes
    }

    public var isEveryDay: Bool { weekdays == Self.everyDay }

    public enum Problem: Equatable, Sendable {
        case noDays
        case tooShort
    }

    public var problem: Problem? {
        if weekdays.intersection(Self.everyDay).isEmpty { return .noDays }
        if start == end || durationMinutes < Self.minimumMinutes { return .tooShort }
        return nil
    }

    public var isValid: Bool { problem == nil }

    /// The occurrence of this window that contains `date`, if any.
    public func interval(containing date: Date, calendar: Calendar) -> DateInterval? {
        guard isValid else { return nil }
        let today = calendar.startOfDay(for: date)
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let occurrence = occurrence(startingOn: day, calendar: calendar) else { continue }
            if occurrence.start <= date && date < occurrence.end { return occurrence }
        }
        return nil
    }

    /// The first start strictly after `date`.
    public func nextStart(after date: Date, calendar: Calendar) -> Date? {
        guard isValid else { return nil }
        let today = calendar.startOfDay(for: date)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let occurrence = occurrence(startingOn: day, calendar: calendar) else { continue }
            if occurrence.start > date { return occurrence.start }
        }
        return nil
    }

    /// The occurrence that starts on `day`, if the window runs that weekday.
    func occurrence(startingOn day: Date, calendar: Calendar) -> DateInterval? {
        guard weekdays.contains(calendar.component(.weekday, from: day)),
              let s = start.date(on: day, calendar: calendar),
              let endDay = calendar.date(byAdding: .day, value: crossesMidnight ? 1 : 0, to: day),
              let e = end.date(on: endDay, calendar: calendar), e > s else { return nil }
        return DateInterval(start: s, end: e)
    }

    /// The minutes of the week this window covers (0 = Sunday 00:00), ignoring daylight saving.
    /// Used to compare schedules, e.g. to tell whether an edit loosens one.
    public var minutesOfWeek: IndexSet {
        var covered = IndexSet()
        guard isValid else { return covered }
        for weekday in weekdays where Self.everyDay.contains(weekday) {
            let first = (weekday - 1) * Self.minutesPerDay + start.minutes
            let last = first + durationMinutes
            if last <= Self.minutesPerWeek {
                covered.insert(integersIn: first..<last)
            } else {
                covered.insert(integersIn: first..<Self.minutesPerWeek)
                covered.insert(integersIn: 0..<(last - Self.minutesPerWeek))
            }
        }
        return covered
    }

    public static func minutesOfWeek(_ windows: [WeeklyWindow]) -> IndexSet {
        windows.reduce(into: IndexSet()) { $0.formUnion($1.minutesOfWeek) }
    }
}
