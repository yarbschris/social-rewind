import Foundation
import Testing
@testable import RewindCore

@Suite struct PostModeTests {
    let noon = TestClock.date(2026, 12, 2, 12, 0)

    @Test func offByDefault() {
        #expect(PlatformScreenTime().postMode == PostModeSettings(enabled: false, minutes: 15))
    }

    @Test func turningOnOrLengtheningLoosens() {
        let off = PostModeSettings(enabled: false, minutes: 15)
        let on15 = PostModeSettings(enabled: true, minutes: 15)
        let on30 = PostModeSettings(enabled: true, minutes: 30)
        let on10 = PostModeSettings(enabled: true, minutes: 10)
        #expect(Loosening.postMode(from: off, to: on15))
        #expect(Loosening.postMode(from: on15, to: on30))
        #expect(!Loosening.postMode(from: on15, to: on10))
        #expect(!Loosening.postMode(from: on15, to: off))
        #expect(!Loosening.postMode(from: off, to: PostModeSettings(enabled: false, minutes: 60)))
    }

    @Test func longSessionIsOneInterval() {
        let schedule = PostModeSchedule(start: noon, minutes: 20)
        #expect(schedule.end == noon.addingTimeInterval(20 * 60))
        #expect(schedule.main == DateInterval(start: noon, end: schedule.end))
        #expect(schedule.backup == nil)
    }

    @Test func defaultSessionGetsABackupToo() {
        // 15 minutes is under the 16-minute interval, so it's laid out like a short session.
        let schedule = PostModeSchedule(start: noon, minutes: 15)
        #expect(schedule.main == DateInterval(start: noon.addingTimeInterval(-60), end: noon.addingTimeInterval(15 * 60)))
        #expect(schedule.backup == DateInterval(start: noon, duration: 16 * 60))
    }

    @Test func shortSessionStartsInThePastWithABackup() {
        let schedule = PostModeSchedule(start: noon, minutes: 5)
        #expect(schedule.end == noon.addingTimeInterval(5 * 60))
        #expect(schedule.main.end == schedule.end)
        #expect(schedule.main.duration == PostModeSchedule.minimumInterval)
        #expect(schedule.backup == DateInterval(start: noon, duration: PostModeSchedule.minimumInterval))
    }

    @Test func policyUnlocksDuringASession() {
        let session = TemporaryUnlock(platform: .instagram, reason: .postMode, start: noon, end: noon.addingTimeInterval(600))
        var settings = PlatformScreenTime()
        settings.postMode.enabled = true
        let policy = LockPolicy(lockedPlatforms: [.instagram], screenTime: [.instagram: settings],
                                unlocks: [session], calendar: TestClock.calendar)
        #expect(policy.status(for: .instagram, at: noon.addingTimeInterval(60))
                == LockStatus(isLocked: false, reason: .temporary(.postMode), until: session.end))
        #expect(!policy.canStartPostMode(for: .instagram, at: noon.addingTimeInterval(60))) // already running
        #expect(policy.canStartPostMode(for: .instagram, at: session.end))
    }

    @Test func cantStartWhenOffOrUnlocked() {
        let off = LockPolicy(lockedPlatforms: [.instagram], screenTime: [.instagram: PlatformScreenTime()], calendar: TestClock.calendar)
        #expect(!off.canStartPostMode(for: .instagram, at: noon))
        var settings = PlatformScreenTime()
        settings.postMode.enabled = true
        let notLocked = LockPolicy(lockedPlatforms: [], screenTime: [.instagram: settings], calendar: TestClock.calendar)
        #expect(!notLocked.canStartPostMode(for: .instagram, at: noon))
    }

    @Test func oldHandoffsOpenTheBrowser() throws {
        let old = try JSONEncoder().encode(["platform": "instagram"])
        var json = try JSONSerialization.jsonObject(with: old) as! [String: Any]
        json["createdAt"] = 0
        let handoff = try JSONDecoder().decode(ShieldHandoff.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(handoff.intent == .openBrowser)
        #expect(handoff.platform == .instagram)
    }
}

@Suite struct PostModeAllowanceTests {
    let noon = TestClock.date(2026, 12, 2, 12, 0)
    let cal = TestClock.calendar

    func policy(allowance: Int, minutes: Int = 15, used: TimeInterval = 0, unlocks: [TemporaryUnlock] = []) -> LockPolicy {
        var settings = PlatformScreenTime()
        settings.postMode = PostModeSettings(enabled: true, minutes: minutes, dailyAllowanceMinutes: allowance)
        var usage = BrowserUsage()
        if used > 0 { usage.add(platform: .instagram, from: noon.addingTimeInterval(-3600), to: noon.addingTimeInterval(-3600 + used), calendar: cal) }
        return LockPolicy(lockedPlatforms: [.instagram], screenTime: [.instagram: settings],
                          unlocks: unlocks, postModeUsage: usage, calendar: cal)
    }

    @Test func offByDefault() {
        #expect(PostModeSettings().dailyAllowanceMinutes == 0)
        #expect(policy(allowance: 0, used: 10 * 3600).postModeSessionMinutes(for: .instagram, at: noon) == 15)
        #expect(policy(allowance: 0).postModeRemaining(for: .instagram, at: noon) == nil)
    }

    @Test func sessionIsShortenedToWhatsLeft() {
        #expect(policy(allowance: 30, used: 20 * 60).postModeSessionMinutes(for: .instagram, at: noon) == 10)
        #expect(policy(allowance: 30, used: 5 * 60).postModeSessionMinutes(for: .instagram, at: noon) == 15)
    }

    @Test func cantStartWithLessThanAMinuteLeft() {
        let p = policy(allowance: 30, used: 29 * 60 + 30)
        #expect(!p.canStartPostMode(for: .instagram, at: noon))
        #expect(p.postModeSessionMinutes(for: .instagram, at: noon) == nil)
    }

    @Test func endedSessionsNotYetSavedStillCount() {
        // Ended at 11:50 but still in `unlocks` (the app hasn't pruned it yet).
        let ended = TemporaryUnlock(platform: .instagram, reason: .postMode,
                                    start: noon.addingTimeInterval(-25 * 60), end: noon.addingTimeInterval(-10 * 60))
        let p = policy(allowance: 30, unlocks: [ended])
        #expect(p.postModeUsedToday(for: .instagram, at: noon) == 15 * 60)
        #expect(p.postModeSessionMinutes(for: .instagram, at: noon) == 15)
    }

    @Test func runningSessionCountsUpToNow() {
        let running = TemporaryUnlock(platform: .instagram, reason: .postMode, start: noon.addingTimeInterval(-300), end: noon.addingTimeInterval(600))
        #expect(policy(allowance: 30, unlocks: [running]).postModeUsedToday(for: .instagram, at: noon) == 300)
    }

    @Test func onlyTodayCounts() {
        let lateLastNight = TemporaryUnlock(platform: .instagram, reason: .postMode,
                                            start: TestClock.date(2026, 12, 1, 23, 55), end: TestClock.date(2026, 12, 2, 0, 5))
        #expect(policy(allowance: 30, unlocks: [lateLastNight]).postModeUsedToday(for: .instagram, at: noon) == 300)
    }

    @Test func raisingOrRemovingTheAllowanceLoosens() {
        let thirty = PostModeSettings(enabled: true, minutes: 15, dailyAllowanceMinutes: 30)
        #expect(Loosening.postMode(from: thirty, to: PostModeSettings(enabled: true, minutes: 15, dailyAllowanceMinutes: 0)))
        #expect(Loosening.postMode(from: thirty, to: PostModeSettings(enabled: true, minutes: 15, dailyAllowanceMinutes: 60)))
        #expect(!Loosening.postMode(from: thirty, to: PostModeSettings(enabled: true, minutes: 15, dailyAllowanceMinutes: 15)))
        #expect(!Loosening.postMode(from: PostModeSettings(enabled: true), to: thirty))
    }

    @Test func settingsFromBeforeTheAllowanceStillLoad() throws {
        let decoded = try JSONDecoder().decode(PostModeSettings.self, from: Data(#"{"enabled":true,"minutes":10}"#.utf8))
        #expect(decoded == PostModeSettings(enabled: true, minutes: 10, dailyAllowanceMinutes: 0))
    }
}
