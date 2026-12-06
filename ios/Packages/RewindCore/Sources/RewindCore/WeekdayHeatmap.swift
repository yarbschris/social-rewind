import Foundation

/// Posts viewed by weekday and two-hour slot over the last four weeks, for "When you scroll".
/// Built from `ViewStats`' hourly counts, which older days don't have.
public struct WeekdayHeatmap: Equatable, Sendable {
    public static let windowDays = 28
    public static let slotHours = 2
    public static let slotCount = 24 / slotHours
    /// Days of hourly history needed before the grid shows.
    public static let neededDays = 7

    public struct Row: Equatable, Sendable {
        /// `Calendar` weekday: 1 is Sunday.
        public var weekday: Int
        /// Posts in each slot, `slotCount` of them, from midnight.
        public var slots: [Int]
    }

    public struct Cell: Equatable, Sendable {
        public var weekday: Int
        /// Index into `Row.slots`; the slot starts at `slot * slotHours`.
        public var slot: Int
        public var startHour: Int { slot * WeekdayHeatmap.slotHours }
    }

    /// One row per weekday, in the calendar's order (`firstWeekday` first).
    public var rows: [Row]
    /// Days in the window from the first one with hourly counts up to today.
    public var daysOfHistory: Int
    /// The slot with the most posts. nil when there are none.
    public var busiest: Cell?
    public var maximum: Int

    public var isReady: Bool { daysOfHistory >= Self.neededDays }

    public init(stats: ViewStats, now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        var grid: [Int: [Int]] = [:]
        for weekday in 1...7 { grid[weekday] = Array(repeating: 0, count: Self.slotCount) }
        var oldest: Int?
        for offset in 0..<Self.windowDays {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today),
                  let hourly = stats.day(ViewStats.dayKey(for: date, calendar: calendar))?.hourly,
                  hourly.count == 24 else { continue }
            oldest = offset
            let weekday = calendar.component(.weekday, from: date)
            for (hour, n) in hourly.enumerated() { grid[weekday]?[hour / Self.slotHours] += n }
        }
        daysOfHistory = oldest.map { $0 + 1 } ?? 0
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        rows = order.map { Row(weekday: $0, slots: grid[$0] ?? []) }

        var best: (cell: Cell, count: Int)?
        for row in rows {
            for (slot, n) in row.slots.enumerated() where n > (best?.count ?? 0) {
                best = (Cell(weekday: row.weekday, slot: slot), n)
            }
        }
        busiest = best?.cell
        maximum = best?.count ?? 0
    }

    /// Shade from 0 (none) to 4 (the busiest), in even steps of the maximum.
    public func level(_ count: Int) -> Int {
        guard count > 0, maximum > 0 else { return 0 }
        return min(4, max(1, Int((Double(count) / Double(maximum) * 4).rounded(.up))))
    }
}
