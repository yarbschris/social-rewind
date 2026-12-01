import Foundation
import Testing
@testable import RewindCore

@Suite struct SleepModeTests {
    let cal = TestClock.calendar
    let night = SleepSettings(enabled: true)  // 22:30–07:00 every day

    func policy(_ sleep: SleepSettings, locked: Set<Platform> = [.instagram], screenTime: PlatformScreenTime = PlatformScreenTime(),
                unlocks: [TemporaryUnlock] = []) -> LockPolicy {
        LockPolicy(lockedPlatforms: locked, screenTime: [.instagram: screenTime], sleep: sleep, unlocks: unlocks, calendar: cal)
    }

    @Test func offByDefault() {
        #expect(SleepSettings().enabled == false)
        #expect(policy(SleepSettings()).status(for: .instagram, at: TestClock.date(2026, 12, 2, 23)).reason == .locked)
    }

    @Test func locksAtNightUntilMorning() {
        let status = policy(night).status(for: .instagram, at: TestClock.date(2026, 12, 2, 23))
        #expect(status == LockStatus(isLocked: true, reason: .sleep, until: TestClock.date(2026, 12, 3, 7)))
    }

    @Test func beatsUnlockWindowsPostModeAndTheLockToggle() {
        let late = WeeklyWindow(start: TimeOfDay(hour: 22, minute: 0), end: TimeOfDay(hour: 23, minute: 59))
        var settings = PlatformScreenTime(unlockWindows: [late])
        settings.postMode.enabled = true
        let at = TestClock.date(2026, 12, 2, 23)
        let session = TemporaryUnlock(platform: .instagram, reason: .postMode, start: at.addingTimeInterval(-60), end: at.addingTimeInterval(600))
        #expect(policy(night, screenTime: settings, unlocks: [session]).status(for: .instagram, at: at).reason == .sleep)
        #expect(policy(night, locked: []).status(for: .instagram, at: at).reason == .sleep)
        #expect(!policy(night, screenTime: settings).canStartPostMode(for: .instagram, at: at))
        #expect(policy(night, screenTime: settings).canStartPostMode(for: .instagram, at: TestClock.date(2026, 12, 2, 12)))
    }

    @Test func blocksTheBrowserBeforeTheLimit() {
        let at = TestClock.date(2026, 12, 2, 23)
        let sleep = night.interval(containing: at, calendar: cal)
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 30, usedToday: 99_999, sleep: sleep, at: at, calendar: cal)
                == .sleep(until: TestClock.date(2026, 12, 3, 7)))
    }

    @Test func turningOffOrShorteningLoosens() {
        var shorter = night
        shorter.window.end = TimeOfDay(hour: 6, minute: 0)
        var longer = night
        longer.window.start = TimeOfDay(hour: 22, minute: 0)
        #expect(Loosening.sleep(from: night, to: SleepSettings(enabled: false)))
        #expect(Loosening.sleep(from: night, to: shorter))
        #expect(!Loosening.sleep(from: night, to: longer))
        #expect(!Loosening.sleep(from: SleepSettings(), to: night))
        #expect(!Loosening.sleep(from: SleepSettings(), to: SleepSettings(enabled: false, window: shorter.window)))
    }

    @Test func registersActivitiesOnlyWithAnApp() {
        #expect(ActivityPlan.repeating(screenTime: [:], sleep: night, platforms: [.instagram]).map(\.name) == ["sleep.daily"])
        #expect(ActivityPlan.repeating(screenTime: [:], sleep: night, platforms: []).isEmpty)
        #expect(ActivityPlan.repeatingPrefixes.contains { "sleep.daily".hasPrefix($0) })
    }
}
