import Foundation
import Testing
@testable import RewindCore

/// A fixed calendar and clock so the tests don't depend on where or when they run.
enum TestClock {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()

    /// `date(2026, 12, 2, 12, 0)` is a Wednesday (weekday 4).
    static func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }
}

@Suite struct LockPolicyTests {
    let noon = TestClock.date(2026, 12, 2, 12, 0)

    @Test func unlockedWhenLockIsOff() {
        let policy = LockPolicy(lockedPlatforms: [], calendar: TestClock.calendar)
        #expect(policy.status(for: .instagram, at: noon) == LockStatus(isLocked: false, reason: .lockOff))
    }

    @Test func lockedByDefault() {
        let policy = LockPolicy(lockedPlatforms: [.instagram], calendar: TestClock.calendar)
        #expect(policy.status(for: .instagram, at: noon) == LockStatus(isLocked: true, reason: .locked))
    }

    @Test func signInUnlockLastsUntilItsEnd() {
        let end = noon.addingTimeInterval(16 * 60)
        let unlock = TemporaryUnlock(platform: .instagram, reason: .signIn, start: noon, end: end)
        let policy = LockPolicy(lockedPlatforms: [.instagram], unlocks: [unlock], calendar: TestClock.calendar)
        #expect(policy.status(for: .instagram, at: noon.addingTimeInterval(60))
                == LockStatus(isLocked: false, reason: .temporary(.signIn), until: end))
        #expect(policy.status(for: .instagram, at: end).isLocked)
        #expect(policy.status(for: .instagram, at: noon.addingTimeInterval(-1)).isLocked)
    }

    @Test func unlockOnlyAppliesToItsPlatform() {
        let unlock = TemporaryUnlock(platform: .tiktok, reason: .signIn, start: noon, end: noon.addingTimeInterval(600))
        let policy = LockPolicy(lockedPlatforms: [.instagram, .tiktok], unlocks: [unlock], calendar: TestClock.calendar)
        #expect(policy.status(for: .instagram, at: noon.addingTimeInterval(1)).isLocked)
        #expect(!policy.status(for: .tiktok, at: noon.addingTimeInterval(1)).isLocked)
    }

    @Test func pruneDropsEndedUnlocks() {
        let ended = TemporaryUnlock(platform: .instagram, reason: .signIn, start: noon, end: noon.addingTimeInterval(60))
        let live = TemporaryUnlock(platform: .instagram, reason: .signIn, start: noon, end: noon.addingTimeInterval(600))
        #expect(LockPolicy.pruned([ended, live], at: noon.addingTimeInterval(60)) == [live])
    }

    @Test func unlockRoundTripsThroughJSON() throws {
        let unlock = TemporaryUnlock(platform: .instagram, reason: .signIn, start: noon, end: noon.addingTimeInterval(60))
        let data = try JSONEncoder().encode(unlock)
        #expect(try JSONDecoder().decode(TemporaryUnlock.self, from: data) == unlock)
    }
}
