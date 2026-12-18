import Foundation
import Testing
@testable import RewindCore

/// The lock screen's buttons, including when iOS shows a label drawn before the state changed.
@Suite struct ShieldButtonTests {
    let cal = TestClock.calendar
    /// Wednesday 2 Dec 2026.
    func at(_ h: Int, _ m: Int = 0) -> Date { TestClock.date(2026, 12, 2, h, m) }

    func policy(focus: [FocusSchedule] = [.work()], focusBreak: FocusBreak? = nil, postMode: Bool = false) -> LockPolicy {
        var screenTime = PlatformScreenTime()
        screenTime.postMode.enabled = postMode
        return LockPolicy(lockedPlatforms: [.instagram], screenTime: [.instagram: screenTime],
                          focus: FocusSettings(schedules: focus), focusBreak: focusBreak, calendar: cal)
    }

    var onBreak: LockPolicy { policy(focusBreak: .starting(at: at(10), sessionEnd: at(17))) }

    @Test func outsideFocusPrimaryOpensAndSecondaryStartsPostModeWhereItCan() {
        let p = policy(focus: [], postMode: true)
        #expect(p.shieldResponse(to: .primary, platform: .instagram, hasPin: true, at: at(10)) == .openFilteredView)
        #expect(p.shieldResponse(to: .secondary, platform: .instagram, hasPin: true, at: at(10)) == .postMode)
        #expect(policy(focus: []).shieldResponse(to: .secondary, platform: .instagram, hasPin: true, at: at(10)) == .close)
        #expect(p.shieldResponse(to: .secondary, platform: nil, hasPin: true, at: at(10)) == .close)
    }

    @Test func duringFocusPrimaryClosesAndSecondaryTakesABreak() {
        let p = policy(postMode: true)
        for platform in [Platform.instagram, nil] {
            #expect(p.shieldResponse(to: .primary, platform: platform, hasPin: true, at: at(10)) == .close)
            #expect(p.shieldResponse(to: .secondary, platform: platform, hasPin: true, at: at(10)) == .takeBreak)
            // No PIN, no break: the button isn't shown, and a stale one closes.
            #expect(p.shieldResponse(to: .secondary, platform: platform, hasPin: false, at: at(10)) == .close)
        }
    }

    /// The reported bug: instagram.com in Safari during a break still showed "Take a break".
    @Test func onABreakThePlatformsSecondaryButtonOpensTheFilteredView() {
        // Whether the label says "Open in Social Rewind" or, stale, "Take a break".
        #expect(onBreak.shieldResponse(to: .secondary, platform: .instagram, hasPin: true, at: at(10, 5)) == .openFilteredView)
        // Close stays Close, whichever layout is showing.
        #expect(onBreak.shieldResponse(to: .primary, platform: .instagram, hasPin: true, at: at(10, 5)) == .close)
        // An extra app isn't shielded on a break; a stale lock screen for one just closes.
        #expect(onBreak.shieldResponse(to: .secondary, platform: nil, hasPin: true, at: at(10, 5)) == .close)
    }

    @Test func afterTheBreakAStaleOpenButtonAsksForAnotherBreak() {
        #expect(onBreak.shieldResponse(to: .secondary, platform: .instagram, hasPin: true, at: at(10, 20)) == .takeBreak)
        #expect(onBreak.shieldResponse(to: .primary, platform: .instagram, hasPin: true, at: at(10, 20)) == .close)
    }
}
