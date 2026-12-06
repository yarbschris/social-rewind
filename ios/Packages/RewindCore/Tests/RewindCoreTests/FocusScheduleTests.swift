import Foundation
import Testing
@testable import RewindCore

@Suite struct FocusScheduleTests {
    let cal = TestClock.calendar
    /// Wednesday 2 Dec 2026.
    func at(_ h: Int, _ m: Int = 0, day: Int = 2) -> Date { TestClock.date(2026, 12, day, h, m) }

    let work = FocusSchedule.work()   // Mon–Fri 9–17
    let sleep = FocusSchedule.sleep() // every day 22–07

    func policy(_ schedules: [FocusSchedule], locked: Set<Platform> = [.instagram], screenTime: PlatformScreenTime = PlatformScreenTime(),
                unlocks: [TemporaryUnlock] = [], focusBreak: FocusBreak? = nil) -> LockPolicy {
        LockPolicy(lockedPlatforms: locked, screenTime: [.instagram: screenTime], focus: FocusSettings(schedules: schedules),
                   focusBreak: focusBreak, unlocks: unlocks, calendar: cal)
    }

    // MARK: Sessions

    @Test func locksDuringASchedule() {
        let status = policy([work]).status(for: .instagram, at: at(10))
        #expect(status == LockStatus(isLocked: true, reason: .focus(name: "Work"), until: at(17)))
        #expect(policy([work]).status(for: .instagram, at: at(18)).reason == .locked)
        #expect(policy([work]).focusSession(at: TestClock.date(2026, 12, 5, 10)) == nil) // Saturday
    }

    @Test func overlappingAndBackToBackSchedulesAreOneSession() {
        let evening = FocusSchedule(name: "Evening", window: WeeklyWindow(start: TimeOfDay(hour: 17, minute: 0), end: TimeOfDay(hour: 22, minute: 0)))
        let session = FocusSettings(schedules: [work, evening, sleep]).session(at: at(16), calendar: cal)
        #expect(session?.end == at(7, day: 3)) // Work → Evening → Sleep
        #expect(session?.name == "Work")
        #expect(session?.upcoming.map(\.name) == ["Evening", "Sleep"])
        #expect(session?.label == "Work, then Evening, then Sleep")
        #expect(session?.runningEnds[work.id] == at(17))
        #expect(policy([work, evening]).status(for: .instagram, at: at(16)).reason == .focus(name: "Work, then Evening"))
        // Once Evening runs, it's no longer "upcoming".
        let later = FocusSettings(schedules: [work, evening]).session(at: at(18), calendar: cal)
        #expect(later?.label == "Evening" && later?.upcoming.isEmpty == true)
        let both = FocusSettings(schedules: [work, FocusSchedule(name: "Meetings", window: WeeklyWindow(start: TimeOfDay(hour: 13, minute: 0),
                                                                                                         end: TimeOfDay(hour: 18, minute: 0)))])
        let overlap = both.session(at: at(14), calendar: cal)
        #expect(overlap?.name == "Work and Meetings")
        #expect(overlap?.end == at(18))
    }

    @Test func beatsUnlockWindowsPostModeAndTheLockToggle() {
        let midday = WeeklyWindow(start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 11, minute: 0))
        var settings = PlatformScreenTime(unlockWindows: [midday])
        settings.postMode.enabled = true
        let post = TemporaryUnlock(platform: .instagram, reason: .postMode, start: at(9, 55), end: at(10, 10))
        #expect(policy([work], screenTime: settings, unlocks: [post]).status(for: .instagram, at: at(10)).reason == .focus(name: "Work"))
        #expect(policy([work], locked: []).status(for: .instagram, at: at(10)).isLocked)
        #expect(!policy([work], screenTime: settings).canStartPostMode(for: .instagram, at: at(10)))
        #expect(policy([work], screenTime: settings).canStartPostMode(for: .instagram, at: at(18)))
    }

    @Test func offSchedulesDoNothing() {
        var off = work
        off.enabled = false
        #expect(policy([off]).focusSession(at: at(10)) == nil)
    }

    // MARK: Breaks

    @Test func aBreakOpensTheViewAndExtraAppsButNotTheApp() {
        let pause = FocusBreak.starting(at: at(10), sessionEnd: at(17))
        #expect(pause.end == at(10, 15))
        let p = policy([work], focusBreak: pause)
        #expect(p.status(for: .instagram, at: at(10, 5)).isLocked)
        #expect(p.activeBreak(at: at(10, 5)) == pause)
        #expect(p.browserFocus(at: at(10, 5)) == nil)
        #expect(p.schedulesLockingExtraApps(at: at(10, 5)).isEmpty)
        #expect(!p.canStartBreak(at: at(10, 5)))
        #expect(!p.canStartPostMode(for: .instagram, at: at(10, 5)))
        // After it ends, everything locks again.
        #expect(p.browserFocus(at: at(10, 15))?.name == "Work")
        #expect(p.schedulesLockingExtraApps(at: at(10, 15)) == [work.id])
        #expect(p.canStartBreak(at: at(10, 15)))
    }

    @Test func aBreakNeverOutlivesTheSession() {
        #expect(FocusBreak.starting(at: at(16, 50), sessionEnd: at(17)).end == at(17))
    }

    @Test func aBreakCountsForNothingOnceTheScheduleIsOff() {
        var off = work
        off.enabled = false
        let pause = FocusBreak.starting(at: at(10), sessionEnd: at(17))
        let p = policy([off], focusBreak: pause)
        #expect(p.activeBreak(at: at(10, 5)) == nil)
        #expect(p.status(for: .instagram, at: at(10, 5)).reason == .locked) // the app is locked as usual, not opened by the break
        #expect(!p.canStartBreak(at: at(10, 5)))
    }

    @Test func browserAccessFollowsTheSession() {
        let p = policy([work])
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 30, usedToday: 99_999, focus: p.browserFocus(at: at(10)), at: at(10), calendar: cal)
                == .focus(name: "Work", until: at(17)))
        let onBreak = policy([work], focusBreak: .starting(at: at(10), sessionEnd: at(17)))
        #expect(BrowserAccess.evaluate(dailyLimitMinutes: 0, usedToday: 0, focus: onBreak.browserFocus(at: at(10, 1)), at: at(10, 1), calendar: cal)
                == .open(remaining: nil))
    }

    // MARK: Editing

    @Test func loosening() {
        let before = FocusSettings(schedules: [work, sleep])
        var shorter = work
        shorter.window.end = TimeOfDay(hour: 16, minute: 0)
        var longer = work
        longer.window.end = TimeOfDay(hour: 18, minute: 0)
        var off = work
        off.enabled = false
        var renamed = work
        renamed.name = "Office"
        #expect(Loosening.focus(from: before, to: FocusSettings(schedules: [sleep])))           // deleted
        #expect(Loosening.focus(from: before, to: FocusSettings(schedules: [off, sleep])))      // turned off
        #expect(Loosening.focus(from: before, to: FocusSettings(schedules: [shorter, sleep])))  // shortened
        #expect(!Loosening.focus(from: before, to: FocusSettings(schedules: [longer, sleep])))
        #expect(!Loosening.focus(from: before, to: FocusSettings(schedules: [renamed, sleep])))
        #expect(!Loosening.focus(from: before, to: FocusSettings(schedules: [work, sleep, .custom()])))
        #expect(!Loosening.focus(from: FocusSettings(schedules: [off]), to: FocusSettings(schedules: [work]))) // turning on
        #expect(!Loosening.focus(from: FocusSettings(schedules: [off]), to: FocusSettings()))                  // deleting an off one
    }

    @Test func deletingADuplicateStillNeedsThePin() {
        // Two schedules over the same hours: deleting one loses no minute of the union, but it may
        // lock its own extra apps, so it still loosens.
        let twin = FocusSchedule(name: "Twin", window: work.window)
        #expect(Loosening.focus(from: FocusSettings(schedules: [work, twin]), to: FocusSettings(schedules: [work])))
    }

    @Test func removingPickedTokensLoosens() {
        #expect(Loosening.removesAny(from: Set([1, 2]), to: Set([1])))
        #expect(!Loosening.removesAny(from: Set([1]), to: Set([1, 2])))
    }

    // MARK: Migration and decoding

    @Test func sleepModeMigratesAsItWas() {
        let on = FocusSettings(migrating: SleepSettings(enabled: true))
        #expect(on.schedules.count == 1)
        #expect(on.schedules[0].name == "Sleep" && on.schedules[0].enabled)
        #expect(on.schedules[0].window == SleepSettings.defaultWindow)
        #expect(on.schedules[0].id == FocusSettings.migratedSleepID)
        #expect(FocusSettings(migrating: SleepSettings()).schedules[0].enabled == false)
        // The same result every time, so the app and the extensions agree before the app saves.
        #expect(FocusSettings(migrating: SleepSettings(enabled: true)) == on)
    }

    @Test func decodesTolerantly() throws {
        let empty = try JSONDecoder().decode(FocusSettings.self, from: Data("{}".utf8))
        #expect(empty == FocusSettings())
        let round = FocusSettings(schedules: [work, sleep])
        #expect(try JSONDecoder().decode(FocusSettings.self, from: JSONEncoder().encode(round)) == round)
    }

    @Test func kindsComeFromTheStartingPointAndOlderSavesAreGuessed() throws {
        #expect(FocusSchedule.work().kind == .work && FocusSchedule.sleep().kind == .sleep && FocusSchedule.custom().kind == .custom)
        #expect(FocusSettings(migrating: SleepSettings()).schedules[0].kind == .sleep)
        var renamed = FocusSchedule.work()
        renamed.name = "Office"
        #expect(try JSONDecoder().decode(FocusSchedule.self, from: JSONEncoder().encode(renamed)).kind == .work)
        // Saved by the first focus build, without a kind.
        let window = try String(data: JSONEncoder().encode(FocusSchedule.work().window), encoding: .utf8)!
        func old(_ name: String) throws -> FocusSchedule.Kind {
            try JSONDecoder().decode(FocusSchedule.self, from: Data(#"{"name":"\#(name)","enabled":true,"window":\#(window)}"#.utf8)).kind
        }
        #expect(try old("Work") == .work)
        #expect(try old("Sleep") == .sleep)
        #expect(try old("Gym") == .custom)
    }
}
