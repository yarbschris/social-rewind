import Foundation
import RewindCore

/// Wording for lock states, shared by the app and the shield screen.
enum LockCopy {
    /// "12:00", "tomorrow at 12:00" or "Thu at 12:00".
    static func moment(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow at \(time)"
        }
        return "\(date.formatted(.dateTime.weekday(.abbreviated))) at \(time)"
    }

    /// A short summary of the native app's state, e.g. "App locked · opens 12:00".
    static func summary(_ status: LockStatus, now: Date = .now) -> String {
        switch status.reason {
        case .lockOff:
            return "App not locked"
        case .locked:
            if let until = status.until { return "App locked · opens \(moment(until, now: now))" }
            return "App locked"
        case .focus(let name):
            if let until = status.until { return focus(name, until: until, now: now) }
            return name
        case .unlockWindow, .temporary:
            if let until = status.until { return "App open until \(moment(until, now: now))" }
            return "App open"
        }
    }

    /// A sentence for the shield, or nil when there's nothing to add.
    static func shieldNote(_ status: LockStatus, now: Date = .now) -> String? {
        guard let until = status.until else { return nil }
        switch status.reason {
        case .locked: return "The app itself opens \(moment(until, now: now))."
        case .focus(let name): return "\(focus(name, until: until, now: now))."
        default: return nil
        }
    }

    /// "Work until 5:00 PM", or "Work, then Evening, until 10:00 PM" for a session's label.
    static func focus(_ label: String, until: Date, now: Date = .now) -> String {
        "\(label)\(label.contains(", then ") ? "," : "") until \(moment(until, now: now))"
    }

    static func weekdays(_ days: Set<Int>, calendar: Calendar = .current) -> String {
        if days == WeeklyWindow.everyDay { return "Every day" }
        if days == [2, 3, 4, 5, 6] { return "Weekdays" }
        if days == [1, 7] { return "Weekends" }
        let symbols = calendar.shortWeekdaySymbols
        return orderedWeekdays(calendar: calendar).filter(days.contains).map { symbols[$0 - 1] }.joined(separator: ", ")
    }

    /// 1…7 starting from the calendar's first weekday.
    static func orderedWeekdays(calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    static func time(_ t: TimeOfDay, calendar: Calendar = .current) -> String {
        let date = t.date(on: Date(), calendar: calendar) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func range(_ window: WeeklyWindow) -> String {
        "\(time(window.start))–\(time(window.end))\(window.crossesMidnight ? " (next day)" : "")"
    }
}
