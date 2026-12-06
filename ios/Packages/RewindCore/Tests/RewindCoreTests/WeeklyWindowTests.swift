import Foundation
import Testing
@testable import RewindCore

private let cal = TestClock.calendar
private func at(_ h: Int, _ m: Int) -> TimeOfDay { TimeOfDay(hour: h, minute: m) }

@Suite struct WeeklyWindowTests {
    // 2026-12-02 is a Wednesday (weekday 4).
    let lunch = WeeklyWindow(start: at(12, 0), end: at(12, 30), weekdays: [2, 3, 4, 5, 6])

    @Test func containsOnlyDuringItsDaysAndTimes() {
        #expect(lunch.interval(containing: TestClock.date(2026, 12, 2, 12, 15), calendar: cal)
                == DateInterval(start: TestClock.date(2026, 12, 2, 12, 0), end: TestClock.date(2026, 12, 2, 12, 30)))
        #expect(lunch.interval(containing: TestClock.date(2026, 12, 2, 12, 30), calendar: cal) == nil) // end is exclusive
        #expect(lunch.interval(containing: TestClock.date(2026, 12, 2, 11, 59), calendar: cal) == nil)
        #expect(lunch.interval(containing: TestClock.date(2026, 12, 6, 12, 15), calendar: cal) == nil) // Sunday
    }

    @Test func nextStartSkipsDaysItDoesntRun() {
        // Friday 13:00 → Monday 12:00
        #expect(lunch.nextStart(after: TestClock.date(2026, 12, 4, 13, 0), calendar: cal) == TestClock.date(2026, 12, 7, 12, 0))
        #expect(lunch.nextStart(after: TestClock.date(2026, 12, 2, 11, 0), calendar: cal) == TestClock.date(2026, 12, 2, 12, 0))
    }

    @Test func crossesMidnightIntoTheNextDay() {
        // Starts Friday nights only.
        let late = WeeklyWindow(start: at(23, 0), end: at(1, 0), weekdays: [6])
        #expect(late.crossesMidnight)
        #expect(late.durationMinutes == 120)
        #expect(late.interval(containing: TestClock.date(2026, 12, 5, 0, 30), calendar: cal)?.start
                == TestClock.date(2026, 12, 4, 23, 0)) // Saturday 00:30 belongs to Friday's window
        #expect(late.interval(containing: TestClock.date(2026, 12, 6, 0, 30), calendar: cal) == nil) // Sunday 00:30
    }

    @Test func validation() {
        #expect(WeeklyWindow(start: at(12, 0), end: at(12, 14)).problem == .tooShort)
        #expect(WeeklyWindow(start: at(12, 0), end: at(12, 0)).problem == .tooShort)
        #expect(WeeklyWindow(start: at(12, 0), end: at(12, 15), weekdays: []).problem == .noDays)
        #expect(WeeklyWindow(start: at(23, 50), end: at(0, 5)).isValid) // 15 minutes across midnight
        #expect(WeeklyWindow(start: at(12, 0), end: at(13, 0), weekdays: []).interval(containing: .now, calendar: cal) == nil)
    }

    @Test func daylightSavingNightKeepsWallClockTimes() {
        // 2026-03-08 is the spring-forward Sunday in New York.
        let night = WeeklyWindow(start: at(22, 0), end: at(7, 0))
        let interval = night.interval(containing: TestClock.date(2026, 3, 8, 6, 0), calendar: cal)
        #expect(interval?.start == TestClock.date(2026, 3, 7, 22, 0))
        #expect(interval?.end == TestClock.date(2026, 3, 8, 7, 0))
        #expect(abs((interval?.duration ?? 0) - 8 * 3600) < 1)
    }

    @Test func minutesOfWeekWrapsFromSaturdayToSunday() {
        let saturdayNight = WeeklyWindow(start: at(23, 30), end: at(0, 30), weekdays: [7])
        let covered = saturdayNight.minutesOfWeek
        #expect(covered.count == 60)
        #expect(covered.contains(0)) // Sunday 00:00
        #expect(covered.contains(WeeklyWindow.minutesPerWeek - 1))
    }
}

@Suite struct UnlockWindowLooseningTests {
    let lunch = WeeklyWindow(start: at(12, 0), end: at(12, 30), weekdays: [2, 3, 4, 5, 6])

    @Test func addingOrLengtheningLoosens() {
        var longer = lunch
        longer.end = at(13, 0)
        var moreDays = lunch
        moreDays.weekdays.insert(7)
        #expect(Loosening.unlockWindows(from: [], to: [lunch]))
        #expect(Loosening.unlockWindows(from: [lunch], to: [longer]))
        #expect(Loosening.unlockWindows(from: [lunch], to: [moreDays]))
    }

    @Test func removingOrShorteningDoesNot() {
        var shorter = lunch
        shorter.end = at(12, 20)
        var fewerDays = lunch
        fewerDays.weekdays.remove(2)
        #expect(!Loosening.unlockWindows(from: [lunch], to: []))
        #expect(!Loosening.unlockWindows(from: [lunch], to: [shorter]))
        #expect(!Loosening.unlockWindows(from: [lunch], to: [fewerDays]))
        #expect(!Loosening.unlockWindows(from: [lunch], to: [lunch]))
    }

    @Test func movingAWindowLoosens() {
        var moved = lunch
        moved.start = at(18, 0)
        moved.end = at(18, 30)
        #expect(Loosening.unlockWindows(from: [lunch], to: [moved]))
    }
}

@Suite struct LockPolicyWindowTests {
    let lunch = WeeklyWindow(start: at(12, 0), end: at(12, 30), weekdays: [2, 3, 4, 5, 6])

    func policy(_ windows: [WeeklyWindow], unlocks: [TemporaryUnlock] = []) -> LockPolicy {
        LockPolicy(lockedPlatforms: [.instagram],
                   screenTime: [.instagram: PlatformScreenTime(unlockWindows: windows)],
                   unlocks: unlocks, calendar: cal)
    }

    @Test func unlockedDuringAWindow() {
        let status = policy([lunch]).status(for: .instagram, at: TestClock.date(2026, 12, 2, 12, 10))
        #expect(status == LockStatus(isLocked: false, reason: .unlockWindow, until: TestClock.date(2026, 12, 2, 12, 30)))
    }

    @Test func lockedOutsideWithTheNextStart() {
        let status = policy([lunch]).status(for: .instagram, at: TestClock.date(2026, 12, 2, 13, 0))
        #expect(status == LockStatus(isLocked: true, reason: .locked, until: TestClock.date(2026, 12, 3, 12, 0)))
    }

    @Test func backToBackWindowsEndTogether() {
        let after = WeeklyWindow(start: at(12, 30), end: at(13, 0), weekdays: [4])
        let status = policy([lunch, after]).status(for: .instagram, at: TestClock.date(2026, 12, 2, 12, 10))
        #expect(status.until == TestClock.date(2026, 12, 2, 13, 0))
    }

    @Test func windowsDontApplyWhenTheLockIsOff() {
        let policy = LockPolicy(lockedPlatforms: [], screenTime: [.instagram: PlatformScreenTime(unlockWindows: [lunch])], calendar: cal)
        #expect(policy.status(for: .instagram, at: TestClock.date(2026, 12, 2, 13, 0)).reason == .lockOff)
    }

    @Test func settingsFromAnOlderBuildStillLoad() throws {
        let decoded = try JSONDecoder().decode(PlatformScreenTime.self, from: Data("{}".utf8))
        #expect(decoded == PlatformScreenTime())
    }
}

@Suite struct ActivityPlanTests {
    let lunch = WeeklyWindow(start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 12, minute: 30))

    @Test func oneDailyActivityPerWindowWhateverItsDays() {
        let weekdays = WeeklyWindow(start: TimeOfDay(hour: 9, minute: 5), end: TimeOfDay(hour: 17, minute: 0), weekdays: [2, 3, 4, 5, 6])
        let plan = ActivityPlan.repeating(screenTime: [.instagram: PlatformScreenTime(unlockWindows: [weekdays])], platforms: [.instagram])
        #expect(plan == [RepeatingActivity(name: "time.0905-1700",
                                           start: DateComponents(hour: 9, minute: 5),
                                           end: DateComponents(hour: 17, minute: 0))])
    }

    @Test func overnightWindowsAreOneDailyActivity() {
        let saturdayNight = WeeklyWindow(start: TimeOfDay(hour: 23, minute: 0), end: TimeOfDay(hour: 1, minute: 0), weekdays: [7])
        let plan = ActivityPlan.repeating(screenTime: [.instagram: PlatformScreenTime(unlockWindows: [saturdayNight])], platforms: [.instagram])
        #expect(plan.map(\.name) == ["time.2300-0100"])
        #expect(plan[0].start.weekday == nil && plan[0].end.weekday == nil)
    }

    @Test func sameTimesShareOneActivity() {
        let weekend = WeeklyWindow(start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 12, minute: 30), weekdays: [1, 7])
        let focus = FocusSettings(schedules: [FocusSchedule(name: "Lunch", window: lunch)])
        let plan = ActivityPlan.repeating(screenTime: [.instagram: PlatformScreenTime(unlockWindows: [lunch, weekend])],
                                          focus: focus, platforms: [.instagram])
        #expect(plan.map(\.name) == ["time.1200-1230"])
    }

    @Test func platformsWithoutAnAppGetNoneButFocusAlwaysDoes() {
        #expect(ActivityPlan.repeating(screenTime: [.instagram: PlatformScreenTime(unlockWindows: [lunch])], platforms: []).isEmpty)
        let focus = FocusSettings(schedules: [.work()])
        #expect(ActivityPlan.repeating(screenTime: [:], focus: focus, platforms: []).map(\.name) == ["time.0900-1700"])
    }

    @Test func offAndInvalidSchedulesGetNone() {
        var off = FocusSchedule.work()
        off.enabled = false
        var noDays = FocusSchedule.sleep()
        noDays.window.weekdays = []
        #expect(ActivityPlan.repeating(screenTime: [:], focus: FocusSettings(schedules: [off, noDays]), platforms: [.instagram]).isEmpty)
    }

    @Test func oldPrefixesAreStillStopped() {
        for old in ["window.instagram.0.daily", "sleep.daily", "sleep.3", "time.0900-1700"] {
            #expect(ActivityPlan.repeatingPrefixes.contains { old.hasPrefix($0) })
        }
        #expect(!ActivityPlan.repeatingPrefixes.contains { "post.instagram".hasPrefix($0) || FocusBreak.activity.hasPrefix($0) })
    }
}
