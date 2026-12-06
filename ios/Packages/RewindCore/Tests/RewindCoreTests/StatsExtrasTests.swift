import Foundation
import Testing
@testable import RewindCore

@Suite struct StatsExtrasTests {
    let cal = TestClock.calendar // en_US_POSIX: the week starts on Sunday
    let now = TestClock.date(2026, 12, 2, 18, 0) // a Wednesday

    func day(_ offset: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        let start = cal.date(byAdding: .day, value: -offset, to: cal.startOfDay(for: now))!
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: start)!
    }

    // MARK: Minutes

    @Test func minutesSeriesFeedsTheSummary() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: day(0, 9), to: day(0, 9, 22), calendar: cal)   // today 22
        usage.add(platform: .instagram, from: day(1, 9), to: day(1, 9, 30), calendar: cal)   // 30
        usage.add(platform: .instagram, from: day(2, 9), to: day(2, 9, 50), calendar: cal)   // 50
        let s = StatsSummary(series: DailySeries(minutes: usage), range: .week, now: now, calendar: cal)
        #expect(s.today == 22)
        #expect(s.average == 40)
        #expect(s.total == 102)
        #expect(s.byPlatform["instagram"] == 102)
        #expect(s.busiestHour == nil) // no hourly data for minutes
        #expect(s.days.filter(\.hasHistory).count == 3)
    }

    @Test func postSeriesMatchesTheOldInitializer() {
        var stats = ViewStats()
        stats.record(platform: .instagram, key: "a", at: day(0, 21), calendar: cal)
        stats.record(platform: .instagram, key: "b", at: day(1, 21), calendar: cal)
        #expect(StatsSummary(stats: stats, range: .week, now: now, calendar: cal)
            == StatsSummary(series: DailySeries(posts: stats), range: .week, now: now, calendar: cal))
    }

    @Test func usageIsKeptSixtyDays() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: day(59), to: day(59, 12, 10), calendar: cal)
        usage.add(platform: .instagram, from: day(61), to: day(61, 12, 10), calendar: cal)
        usage.prune(now: now, calendar: cal)
        #expect(usage.days.count == 1)
    }

    // MARK: Heatmap

    @Test func heatmapNeedsAWeek() {
        var stats = ViewStats()
        for offset in 0..<6 { stats.record(platform: .instagram, key: "\(offset)", at: day(offset, 21), calendar: cal) }
        let map = WeekdayHeatmap(stats: stats, now: now, calendar: cal)
        #expect(map.daysOfHistory == 6)
        #expect(!map.isReady)
        stats.record(platform: .instagram, key: "6", at: day(6, 21), calendar: cal)
        #expect(WeekdayHeatmap(stats: stats, now: now, calendar: cal).isReady)
    }

    @Test func heatmapGroupsByWeekdayAndSlot() {
        var stats = ViewStats()
        // Today (Wednesday) 21:xx three posts, and a week ago (also Wednesday) 22:xx two more.
        for i in 0..<3 { stats.record(platform: .instagram, key: "t\(i)", at: day(0, 21), calendar: cal) }
        for i in 0..<2 { stats.record(platform: .instagram, key: "w\(i)", at: day(7, 22), calendar: cal) }
        stats.record(platform: .instagram, key: "m", at: day(2, 8), calendar: cal) // Monday 8:xx
        let map = WeekdayHeatmap(stats: stats, now: now, calendar: cal)
        #expect(map.rows.map(\.weekday) == [1, 2, 3, 4, 5, 6, 7]) // Sunday first in en_US
        #expect(map.rows[3].slots[10] == 3) // Wednesday, 20–22
        #expect(map.rows[3].slots[11] == 2) // Wednesday, 22–24
        #expect(map.rows[1].slots[4] == 1)  // Monday, 8–10
        #expect(map.busiest == .init(weekday: 4, slot: 10))
        #expect(map.busiest?.startHour == 20)
        #expect(map.level(0) == 0 && map.level(1) == 2 && map.level(3) == 4)
    }

    @Test func heatmapFollowsTheFirstWeekday() {
        var monday = cal
        monday.firstWeekday = 2
        let map = WeekdayHeatmap(stats: ViewStats(), now: now, calendar: monday)
        #expect(map.rows.map(\.weekday) == [2, 3, 4, 5, 6, 7, 1])
        #expect(map.busiest == nil && map.daysOfHistory == 0)
    }

    // MARK: Post mode

    @Test func postModeHistory() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: day(1, 9), to: day(1, 9, 15), calendar: cal)
        usage.add(platform: .instagram, from: day(3, 9), to: day(3, 9, 12), calendar: cal)
        usage.add(platform: .instagram, from: day(0, 9), to: day(0, 9, 5), calendar: cal)
        let h = PostModeHistory(usage: usage, todaySeconds: 8 * 60, range: .week, now: now, calendar: cal)
        #expect(h.days.map(\.minutes) == [0, 0, 0, 12, 0, 15, 8]) // today's running session replaces the stored 5
        #expect(h.totalMinutes == 35)
        #expect(h.daysWithout == 4)
        #expect(PostModeHistory(usage: usage, range: .week, now: now, calendar: cal).days.last?.minutes == 5)
    }
}
