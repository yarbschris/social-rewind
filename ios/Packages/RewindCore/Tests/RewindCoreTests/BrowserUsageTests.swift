import Foundation
import Testing
@testable import RewindCore

@Suite struct BrowserUsageTests {
    let cal = TestClock.calendar

    @Test func addsAndSplitsAtMidnight() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: TestClock.date(2026, 12, 2, 23, 50), to: TestClock.date(2026, 12, 3, 0, 5), calendar: cal)
        #expect(usage.seconds(platform: .instagram, on: TestClock.date(2026, 12, 2, 12), calendar: cal) == 600)
        #expect(usage.seconds(platform: .instagram, on: TestClock.date(2026, 12, 3, 12), calendar: cal) == 300)
        #expect(usage.seconds(platform: .tiktok, on: TestClock.date(2026, 12, 3, 12), calendar: cal) == 0)
    }

    @Test func ignoresBackwardsIntervals() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: TestClock.date(2026, 12, 2, 12), to: TestClock.date(2026, 12, 2, 11), calendar: cal)
        #expect(usage == BrowserUsage())
    }

    @Test func prunesOldDays() {
        var usage = BrowserUsage()
        usage.add(platform: .instagram, from: TestClock.date(2026, 11, 1, 12), to: TestClock.date(2026, 11, 1, 13), calendar: cal)
        usage.add(platform: .instagram, from: TestClock.date(2026, 12, 2, 12), to: TestClock.date(2026, 12, 2, 13), calendar: cal)
        usage.prune(now: TestClock.date(2026, 12, 2, 14), calendar: cal)
        #expect(usage.days.count == 1)
    }

    @Test func accessFollowsTheLimit() {
        let noon = TestClock.date(2026, 12, 2, 12)
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 0, usedToday: 99_999, at: noon, calendar: cal) == .open(remaining: nil))
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 30, usedToday: 20 * 60, at: noon, calendar: cal) == .open(remaining: 600))
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 30, usedToday: 30 * 60, at: noon, calendar: cal)
                == .limitReached(until: TestClock.date(2026, 12, 3)))
    }

    @Test func removingOrRaisingTheLimitLoosens() {
        #expect(Loosening.dailyLimit(from: 30, to: 0))
        #expect(Loosening.dailyLimit(from: 30, to: 45))
        #expect(!Loosening.dailyLimit(from: 30, to: 15))
        #expect(!Loosening.dailyLimit(from: 0, to: 30))
        #expect(!Loosening.dailyLimit(from: 0, to: 0))
    }
}
