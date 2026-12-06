import Foundation
import Testing
@testable import RewindCore

@Suite struct StatsSummaryTests {
    let cal = TestClock.calendar
    let now = TestClock.date(2026, 12, 2, 18, 0) // a Wednesday

    /// `counts[0]` is today, `counts[1]` yesterday, and so on. Each post is recorded at `hour`.
    func stats(_ counts: [Int], hour: Int = 21) -> ViewStats {
        var s = ViewStats()
        for (offset, n) in counts.enumerated() {
            let day = cal.date(byAdding: .day, value: -offset, to: cal.startOfDay(for: now))!
            let at = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
            for i in 0..<max(n, 0) { s.record(platform: .instagram, key: "\(offset)-\(i)", at: at, calendar: cal) }
            if n == 0 { s.record(platform: .instagram, key: "seed-\(offset)", at: at, calendar: cal) } // marks the day as recorded
        }
        return s
    }

    @Test func noHistory() {
        let s = StatsSummary(stats: ViewStats(), range: .week, now: now, calendar: cal)
        #expect(s.days.count == 7)
        #expect(s.average == nil && s.todayVersusAverage == nil && s.previousTotal == nil)
        #expect(s.streak == 0 && s.lightest == nil && s.busiestHour == nil)
    }

    @Test func firstDayHasNoAverage() {
        let s = StatsSummary(stats: stats([5]), range: .week, now: now, calendar: cal)
        #expect(s.today == 5)
        #expect(s.average == nil)
        #expect(s.days.filter(\.hasHistory).count == 1)
    }

    @Test func averageSkipsTodayAndDaysBeforeHistory() {
        // today 10, then 20, 40 (history starts 2 days ago)
        let s = StatsSummary(stats: stats([10, 20, 40]), range: .week, now: now, calendar: cal)
        #expect(s.average == 30)
        #expect(s.todayVersusAverage == -20)
        #expect(s.daysCounted == 2)
        #expect(s.total == 70)
    }

    @Test func streakAndLightestHeaviest() {
        // today 1; yesterday 10, then 12, 50, 8 → average 20; under: 10, 12, 8 → streak 2 (10, 12), then 50 breaks it
        let s = StatsSummary(stats: stats([1, 10, 12, 50, 8]), range: .week, now: now, calendar: cal)
        #expect(s.average == 20)
        #expect(s.daysUnderAverage == 3)
        #expect(s.streak == 2)
        #expect(s.lightest?.count == 8)
        #expect(s.heaviest?.count == 50)
    }

    @Test func changeAgainstThePreviousWeek() {
        // This week: 7 days of 10 = 70. Previous week: 7 days of 20 = 140 → −50%.
        let s = StatsSummary(stats: stats(Array(repeating: 10, count: 7) + Array(repeating: 20, count: 7)),
                             range: .week, now: now, calendar: cal)
        #expect(s.previousTotal == 140)
        #expect(s.changePercent == -50)
    }

    @Test func noChangeAgainstAPartlyEmptyPreviousWeek() {
        // History starts 10 days ago: the previous week has only 3 days of it.
        let s = StatsSummary(stats: stats(Array(repeating: 10, count: 10)), range: .week, now: now, calendar: cal)
        #expect(s.previousTotal == nil)
        #expect(s.changePercent == nil)
    }

    @Test func todaysUnfinishedDayDoesntReadAsADrop() {
        // Same habit both weeks (20 a day), but only 2 posts so far today.
        let s = StatsSummary(stats: stats([2] + Array(repeating: 20, count: 13)), range: .week, now: now, calendar: cal)
        #expect(s.changePercent == 0)
    }

    @Test func busiestTwoHours() {
        var s = stats([3, 3], hour: 21)
        s.record(platform: .instagram, key: "morning", at: cal.date(bySettingHour: 8, minute: 0, second: 0, of: now)!, calendar: cal)
        let summary = StatsSummary(stats: s, range: .week, now: now, calendar: cal)
        #expect(summary.busiestHour == 20 || summary.busiestHour == 21) // the window covering 21:00
        #expect(summary.byPlatform["instagram"] == 7)
    }

    @Test func statsFromBeforeHourlyCountsStillLoad() throws {
        let json = #"{"days":{"2026-12-01":{"counts":{"instagram":4},"seenKeys":{}}}}"#
        let decoded = try JSONDecoder().decode(ViewStats.self, from: Data(json.utf8))
        #expect(decoded.count(platform: .instagram, on: TestClock.date(2026, 12, 1, 12), calendar: cal) == 4)
        #expect(decoded.day("2026-12-01")?.hourly == [])
    }
}
