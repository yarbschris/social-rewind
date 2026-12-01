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
