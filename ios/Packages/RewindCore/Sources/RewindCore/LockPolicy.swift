import Foundation

/// A time-limited unlock of one platform's native app. Saved in the App Group with its end date,
/// so the Screen Time extension sees it too and both sides agree on what's shielded.
public struct TemporaryUnlock: Codable, Sendable, Equatable {
    public enum Reason: String, Codable, Sendable {
        /// "Unlock to approve" a login in the native app. Ends when the user comes back to Social Rewind.
        case signIn
        /// Post mode: the real app for a set time. Coming back to Social Rewind doesn't end it.
        case postMode
    }

    public var platform: Platform
    public var reason: Reason
    public var start: Date
    public var end: Date

    public init(platform: Platform, reason: Reason, start: Date, end: Date) {
        self.platform = platform
        self.reason = reason
        self.start = start
        self.end = end
    }

    public func isActive(at now: Date) -> Bool { start <= now && now < end }
}

/// Whether a platform's native app should be shielded at a moment, and why.
public struct LockStatus: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        /// Unlocked: the user hasn't locked this platform's app.
        case lockOff
        /// Locked: nothing unlocks it right now. `until` is the next unlock window's start, if any.
        case locked
        /// Unlocked by one of the user's unlock windows.
        case unlockWindow
        /// Locked by a focus schedule, whatever else applies. `name` is the session's label ("Work",
        /// "Work, then Evening");
        /// `until` is when the session ends. A PIN break doesn't change this: it never opens the app.
        case focus(name: String)
        /// Unlocked for a while (sign-in or post mode).
        case temporary(TemporaryUnlock.Reason)
    }

    public var isLocked: Bool
    public var reason: Reason
    /// When this state ends, if it's known to end.
    public var until: Date?

    public init(isLocked: Bool, reason: Reason, until: Date? = nil) {
        self.isLocked = isLocked
        self.reason = reason
        self.until = until
    }
}

/// The one place that decides whether a platform's native app is shielded. The app and the
/// DeviceActivityMonitor extension both evaluate it from what's saved in the App Group, so a
/// re-shield from either side can never undo an unlock the other side knows about.
public struct LockPolicy: Sendable {
    /// Platforms the user has switched "Lock the app" on for.
    public var lockedPlatforms: Set<Platform>
    public var screenTime: [Platform: PlatformScreenTime]
    public var focus: FocusSettings
    /// A PIN break from the focus session, if one was taken. Only counts while a session runs.
    public var focusBreak: FocusBreak?
    public var unlocks: [TemporaryUnlock]
    /// Post-mode time from sessions that have been taken out of `unlocks`.
    public var postModeUsage: BrowserUsage
    public var calendar: Calendar

    public init(lockedPlatforms: Set<Platform>,
                screenTime: [Platform: PlatformScreenTime] = [:],
                focus: FocusSettings = FocusSettings(),
                focusBreak: FocusBreak? = nil,
                unlocks: [TemporaryUnlock] = [],
                postModeUsage: BrowserUsage = BrowserUsage(),
                calendar: Calendar = .current) {
        self.lockedPlatforms = lockedPlatforms
        self.screenTime = screenTime
        self.focus = focus
        self.focusBreak = focusBreak
        self.unlocks = unlocks
        self.postModeUsage = postModeUsage
        self.calendar = calendar
    }

    /// Precedence: focus > temporary unlock (post mode, sign-in) > unlock window > locked.
    /// A focus session locks every picked app, even one whose lock is off, and a break doesn't
    /// change that.
    public func status(for platform: Platform, at now: Date) -> LockStatus {
        if let session = focusSession(at: now) {
            return LockStatus(isLocked: true, reason: .focus(name: session.label), until: session.end)
        }
        guard lockedPlatforms.contains(platform) else { return LockStatus(isLocked: false, reason: .lockOff) }
        if let unlock = activeUnlock(for: platform, at: now) {
            return LockStatus(isLocked: false, reason: .temporary(unlock.reason), until: unlock.end)
        }
        let windows = screenTime[platform]?.unlockWindows ?? []
        if let end = windowEnd(windows, at: now) {
            return LockStatus(isLocked: false, reason: .unlockWindow, until: end)
        }
        let next = windows.compactMap { $0.nextStart(after: now, calendar: calendar) }.min()
        return LockStatus(isLocked: true, reason: .locked, until: next)
    }

    /// When the unlock windows containing `now` end. Overlapping or back-to-back windows count as one.
    func windowEnd(_ windows: [WeeklyWindow], at now: Date) -> Date? {
        guard var end = windows.compactMap({ $0.interval(containing: now, calendar: calendar)?.end }).max() else { return nil }
        // Follow windows that start exactly as (or before) the current one ends. Bounded: a week of
        // back-to-back windows can't chain more than a few times per window.
        for _ in 0..<(windows.count * 8) {
            guard let later = windows.compactMap({ $0.interval(containing: end, calendar: calendar)?.end }).max(),
                  later > end else { break }
            end = later
        }
        return end
    }

    /// The temporary unlock in force, if any. With several, the one that lasts longest.
    public func activeUnlock(for platform: Platform, at now: Date) -> TemporaryUnlock? {
        unlocks.filter { $0.platform == platform && $0.isActive(at: now) }.max { $0.end < $1.end }
    }

    /// Whether a post-mode session can start: not during a focus session (break or not), the app is locked, post mode is on,
    /// no session is running, and at least a minute of the daily allowance is left.
    public func canStartPostMode(for platform: Platform, at now: Date) -> Bool {
        focusSession(at: now) == nil
            && lockedPlatforms.contains(platform)
            && screenTime[platform]?.postMode.enabled == true
            && !unlocks.contains { $0.platform == platform && $0.reason == .postMode && $0.isActive(at: now) }
            && (postModeRemaining(for: platform, at: now).map { $0 >= 60 } ?? true)
    }

    /// How long a session started now would last, in minutes: the session length, or what's left of
    /// the daily allowance if that's less. nil when a session can't start.
    public func postModeSessionMinutes(for platform: Platform, at now: Date) -> Int? {
        guard canStartPostMode(for: platform, at: now), let settings = screenTime[platform]?.postMode else { return nil }
        guard let remaining = postModeRemaining(for: platform, at: now) else { return settings.minutes }
        return max(1, min(settings.minutes, Int(remaining / 60)))
    }

    /// Post-mode time today: finished sessions in `postModeUsage`, plus every session still in
    /// `unlocks` (running, or ended but not yet moved to the usage), counted up to now.
    public func postModeUsedToday(for platform: Platform, at now: Date) -> TimeInterval {
        let midnight = calendar.startOfDay(for: now)
        let pending = unlocks
            .filter { $0.platform == platform && $0.reason == .postMode }
            .reduce(0.0) { total, session in
                total + max(0, min(session.end, now).timeIntervalSince(max(session.start, midnight)))
            }
        return postModeUsage.seconds(platform: platform, on: now, calendar: calendar) + pending
    }

    /// What's left of today's post-mode allowance, or nil without one.
    public func postModeRemaining(for platform: Platform, at now: Date) -> TimeInterval? {
        guard let allowance = screenTime[platform]?.postMode.dailyAllowanceMinutes, allowance > 0 else { return nil }
        return max(0, TimeInterval(allowance * 60) - postModeUsedToday(for: platform, at: now))
    }

    /// The focus session in force, if any.
    public func focusSession(at now: Date) -> FocusSettings.Session? { focus.session(at: now, calendar: calendar) }

    /// The break in force: taken, not over, and a session is still running. A break left over
    /// from a schedule that was turned off or ended counts for nothing.
    public func activeBreak(at now: Date) -> FocusBreak? {
        guard let focusBreak, focusBreak.isActive(at: now), focusSession(at: now) != nil else { return nil }
        return focusBreak
    }

    /// The session that keeps Social Rewind's filtered view closed: a running one, unless on a break.
    public func browserFocus(at now: Date) -> FocusSettings.Session? {
        activeBreak(at: now) == nil ? focusSession(at: now) : nil
    }

    /// Schedules whose extra apps are shielded now: the running ones, unless on a break.
    public func schedulesLockingExtraApps(at now: Date) -> [UUID] {
        browserFocus(at: now)?.schedules.map(\.id) ?? []
    }

    /// Whether a break can start now: a session is running and no break is.
    public func canStartBreak(at now: Date) -> Bool {
        focusSession(at: now) != nil && activeBreak(at: now) == nil
    }

    /// Drops unlocks that have ended.
    public static func pruned(_ unlocks: [TemporaryUnlock], at now: Date) -> [TemporaryUnlock] {
        unlocks.filter { $0.end > now }
    }
}
