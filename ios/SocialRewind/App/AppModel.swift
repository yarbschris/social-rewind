import SwiftUI
import Observation
import FamilyControls
import DeviceActivity
import RewindCore
import UserNotifications
import os

private let log = Logger(subsystem: "app.socialrewind", category: "AppModel")

@MainActor
@Observable
final class AppModel {
    @ObservationIgnored private let store = SharedStore()

    private(set) var rulePacks: [Platform: LoadedRulePack] = [:]
    private(set) var settings: [Platform: PlatformSettings] = [:]
    private(set) var selections: [Platform: FamilyActivitySelection] = [:]
    /// Each focus schedule's extra apps, by schedule id.
    private(set) var focusSelections: [UUID: FamilyActivitySelection] = [:]
    private(set) var lockedPlatforms: Set<Platform> = []
    private(set) var stats: ViewStats
    /// Time in each filtered browser per day, for daily limits.
    private(set) var browserUsage: BrowserUsage
    /// Time in post mode per day, from finished sessions.
    private(set) var postModeUsage: BrowserUsage
    /// When the current visit to each open browser started counting.
    @ObservationIgnored private var visitStarts: [Platform: Date] = [:]
    private(set) var lastRuleRefresh: Date?
    /// Known account handles. A change makes an open browser reload so the page-world bundle gets it.
    private(set) var usernames: [Platform: String] = [:]
    private(set) var ruleRefreshStatus: String?

    /// A transient mode (the pack's `transient` modes, e.g. Instagram's Stories view) each browser
    /// is showing. Never saved: it lasts until the user leaves it or the saved settings change.
    private var transientModes: [Platform: String] = [:]

    /// The platform shown full screen in a filtered browser.
    var openPlatform: Platform?
    /// A post-mode countdown being shown, for this platform's native app.
    var postModeCountdown: Platform?
    /// Each platform's web view, kept between opens.
    @ObservationIgnored let browserSessions = BrowserSessionStore()

    /// Optional PIN for changes that loosen restrictions. nil = off.
    private(set) var settingsPin: SettingsPin?
    /// A loosening change waiting for the PIN. RootView presents it.
    var pinPrompt: PinPrompt?
    @ObservationIgnored private var unlockedUntil: Date?

    /// Whether Social Rewind may post notifications. nil until checked. The shield's "Open in
    /// Social Rewind" button can only reach the app through a notification, so locking is a dead
    /// end without them.
    private(set) var notificationsAllowed: Bool?

    /// Time-limited unlocks of native apps, mirrored from the App Group (`LockPolicy`).
    /// A sign-in unlock lets the user approve a login in the native app (Instagram's two-factor).
    /// It ends when Social Rewind comes back to the foreground, or when its 16-minute Screen Time
    /// backstop ends, whichever is first.
    private(set) var temporaryUnlocks: [TemporaryUnlock] = []
    /// Each platform's unlock windows. Change through the setters, which ask for the PIN when loosening.
    private(set) var screenTime: [Platform: PlatformScreenTime] = [:]
    /// Focus schedules, for every platform. Change through `saveFocusSchedule` and friends.
    private(set) var focus: FocusSettings
    /// The PIN break from a focus session, if one was taken.
    private(set) var focusBreak: FocusBreak?
    /// Why the last schedule change couldn't be registered with Screen Time, if it couldn't.
    private(set) var scheduleProblem: String?
    @ObservationIgnored private var wasInBackground = false

    var onboardingComplete: Bool {
        didSet { store.onboardingComplete = onboardingComplete }
    }

    /// Change through `setReminders`, which asks for the PIN when a change loosens them.
    private(set) var reminders: ReminderSettings {
        didSet { store.reminders = reminders }
    }

    var developer: DeveloperSettings {
        didSet {
            store.developer = developer
            if developer.autoUpdateRules && !oldValue.autoUpdateRules {
                Task { await refreshRulesIfNeeded(force: true) }
            }
        }
    }

    init() {
        onboardingComplete = store.onboardingComplete
        reminders = store.reminders
        developer = store.developer
        settingsPin = store.settingsPin
        stats = store.stats
        browserUsage = store.browserUsage
        postModeUsage = store.postModeUsage
        focus = store.focus
        focusBreak = store.focusBreak
        for schedule in focus.schedules {
            focusSelections[schedule.id] = store.focusSelection(for: schedule.id)
        }
        lastRuleRefresh = store.lastRuleRefresh
        for platform in Platform.allCases where platform.isAvailable {
            if let pack = RulePackLoader.load(platform) {
                rulePacks[platform] = pack
            } else {
                log.error("No rule pack for \(platform.rawValue, privacy: .public). Did the engine build script run?")
            }
            settings[platform] = store.settings(for: platform)
            usernames[platform] = store.username(for: platform)
            selections[platform] = store.selection(for: platform)
            if store.isLocked(platform) { lockedPlatforms.insert(platform) }
            screenTime[platform] = store.screenTime(for: platform)
        }
        temporaryUnlocks = LockPolicy.pruned(store.temporaryUnlocks, at: .now)
        applyDuePinReset()
    }

    // MARK: Settings

    func rulePack(for platform: Platform) -> LoadedRulePack? { rulePacks[platform] }

    func settings(for platform: Platform) -> PlatformSettings {
        if let s = settings[platform] { return s }
        if let pack = rulePacks[platform]?.pack { return .defaults(for: pack) }
        return PlatformSettings()
    }

    /// Transient modes the browser may offer right now.
    func offeredTransientModes(for platform: Platform) -> [String] {
        rulePacks[platform]?.offeredTransientModes(for: settings(for: platform)) ?? []
    }

    /// The transient mode the browser is showing, if it's still offered.
    func transientMode(for platform: Platform) -> String? {
        guard let id = transientModes[platform], offeredTransientModes(for: platform).contains(id) else { return nil }
        return id
    }

    /// Enters (or, with nil, leaves) a transient mode. Never saved, and never looser than the saved
    /// settings: a transient mode is a mode, so every enabled feature still applies on top of it.
    func setTransientMode(_ id: String?, for platform: Platform) {
        if let id, !offeredTransientModes(for: platform).contains(id) { return }
        transientModes[platform] = id
    }

    /// What the browser runs with: the saved settings, with a transient mode swapped in.
    private func browserSettings(for platform: Platform) -> PlatformSettings {
        var s = settings(for: platform)
        if let id = transientMode(for: platform) { s.mode = id }
        return s
    }

    /// Applies the change, or holds it for the PIN if it loosens a restriction.
    func updateSettings(for platform: Platform, _ mutate: (inout PlatformSettings) -> Void) {
        let old = settings(for: platform)
        var new = old
        mutate(&new)
        guard new != old else { return }
        let loosens = rulePacks[platform].map { Loosening.platformSettings(from: old, to: new, pack: $0.pack) } ?? true
        guarded(loosens: loosens, "Loosening \(platform.displayName)'s filters needs your settings PIN.",
                undo: { $0.settings[platform] = old }) { model in
            model.settings[platform] = new
            model.store.setSettings(new, for: platform)
            model.transientModes[platform] = nil
        }
    }

    func setReminders(_ new: ReminderSettings) {
        let old = reminders
        guard new != old else { return }
        guarded(loosens: Loosening.reminders(from: old, to: new), "Making reminders less frequent needs your settings PIN.",
                undo: { $0.reminders = old }) { $0.reminders = new }
    }

    // MARK: Settings PIN

    /// True when there's no PIN, or it was entered in the last few minutes.
    var settingsUnlocked: Bool {
        guard settingsPin != nil else { return true }
        return unlockedUntil.map { $0 > .now } ?? false
    }

    /// Runs `action` now unless it loosens a restriction while a PIN is set; then it waits for
    /// the PIN. `undo` re-assigns the current value so a control the user flipped snaps back.
    func guarded(loosens: Bool, _ reason: String,
                 undo: ((AppModel) -> Void)? = nil, _ action: @escaping (AppModel) -> Void) {
        if !loosens || settingsUnlocked {
            action(self)
        } else {
            undo?(self)
            pinPrompt = PinPrompt(reason: reason) { [weak self] in if let self { action(self) } }
        }
    }

    /// Always asks for the PIN when one is set, even within the few minutes after it was entered.
    /// For changing or turning off the PIN itself, so an unlocked phone handed over for a moment
    /// isn't enough to remove it.
    func requirePin(_ reason: String, _ action: @escaping (AppModel) -> Void) {
        guard settingsPin != nil else { return action(self) }
        pinPrompt = PinPrompt(reason: reason) { [weak self] in if let self { action(self) } }
    }

    /// Checks the PIN for the pending prompt; on success, unlocks for a few minutes and runs it.
    func enterPin(_ pin: String) -> SettingsPin.Attempt {
        guard var lock = settingsPin else { return .correct }
        let result = lock.attempt(pin)
        settingsPin = lock
        store.settingsPin = lock
        if result == .correct {
            unlockedUntil = Date.now.addingTimeInterval(SettingsPin.unlockDuration)
            let action = pinPrompt?.action
            pinPrompt = nil
            action?()
        }
        return result
    }

    /// Turns the PIN on, or changes it. Changing an existing PIN goes through `requirePin` first.
    @discardableResult
    func setPin(_ pin: String) -> Bool {
        guard let lock = SettingsPin(pin: pin) else { return false }
        settingsPin = lock
        store.settingsPin = lock
        unlockedUntil = nil
        return true
    }

    func removePin() {
        requirePin("Turning off the settings PIN needs the PIN.") { model in
            model.settingsPin = nil
            model.store.settingsPin = nil
            model.unlockedUntil = nil
        }
    }

    func requestPinReset() {
        guard var lock = settingsPin else { return }
        lock.requestReset()
        settingsPin = lock
        store.settingsPin = lock
    }

    func cancelPinReset() {
        guard var lock = settingsPin else { return }
        lock.cancelReset()
        settingsPin = lock
        store.settingsPin = lock
    }

    /// "Forgot PIN" removes the PIN once its waiting period has passed. Checked at launch and on
    /// returning to the app.
    func applyDuePinReset() {
        guard settingsPin?.resetIsDue() == true else { return }
        settingsPin = nil
        store.settingsPin = nil
    }

    /// Leaving the app locks settings again.
    func lockSettings() {
        unlockedUntil = nil
    }

    func username(for platform: Platform) -> String? { usernames[platform] }

    /// Sets (or clears, with nil/empty) the account handle. Returns false if it's invalid.
    @discardableResult
    func setUsername(_ username: String?, for platform: Platform) -> Bool {
        let trimmed = username?.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard let trimmed, !trimmed.isEmpty else {
            usernames[platform] = nil
            store.setUsername(nil, for: platform)
            return true
        }
        guard Username.isValid(trimmed) else { return false }
        if usernames[platform] != trimmed {
            usernames[platform] = trimmed
            store.setUsername(trimmed, for: platform)
        }
        return true
    }

    // MARK: Browser support

    /// Both engine bundles, each wrapped with the config as a closure constant. nil → fail closed.
    func injectedScripts(for platform: Platform) -> InjectedScripts? {
        guard let pack = rulePacks[platform], let sources = RulePackLoader.engineSources() else { return nil }
        #if DEBUG
        let (debug, experimental) = (developer.debugOverlay, developer.experimentalNetworkFiltering)
        #else
        // The Developer section only exists in development builds; never carry its switches over.
        let (debug, experimental) = (false, false)
        #endif
        let config = EngineConfig(platform: platform,
                                  settings: browserSettings(for: platform),
                                  rules: pack,
                                  username: usernames[platform],
                                  debug: debug,
                                  experimental: experimental)
        do {
            return InjectedScripts(page: try EngineConfigBuilder.wrap(bundleSource: sources.page, config: config),
                                   isolated: try EngineConfigBuilder.wrap(bundleSource: sources.isolated, config: config))
        } catch {
            log.error("Config build failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func routeGuard(for platform: Platform) -> RouteGuard? {
        guard let pack = rulePacks[platform]?.pack else { return nil }
        return RouteGuard(pack: pack, settings: browserSettings(for: platform), username: usernames[platform])
    }

    func liveUpdateScript(for platform: Platform) -> String? {
        guard let pack = rulePacks[platform]?.pack else { return nil }
        return try? EngineConfigBuilder.updateScript(settings: browserSettings(for: platform), rules: pack)
    }

    func handle(_ untrusted: BridgeEvent, from platform: Platform) {
        guard let event = untrusted.validated() else { return }
        switch event {
        case .postViewed(let key, _):
            stats.record(platform: platform, key: key)
            stats.prune()
            store.stats = stats
        case .identity(let username):
            // The page is untrusted and the identity selector unverified, so it only fills in a
            // missing username. A username the user typed always wins.
            if usernames[platform] == nil { setUsername(username, for: platform) }
        case .error(let message):
            log.error("Engine error: \(message, privacy: .public)")
        case .ready(let engineVersion, let revision):
            log.debug("Engine \(engineVersion) ready with rules r\(revision)")
        case .routeBlocked, .ruleHit, .unknown:
            break
        }
    }

    // MARK: Daily limits (in the app, ADR 0013)

    /// The browser is on screen: start counting.
    func browserDidOpen(_ platform: Platform, at now: Date = .now) {
        visitStarts[platform] = now
    }

    /// The browser closed: count the visit and stop.
    func browserDidClose(_ platform: Platform, at now: Date = .now) {
        recordUsage(platform, at: now)
        visitStarts[platform] = nil
    }

    /// Adds the time since the visit's last checkpoint, and starts a new one.
    func recordUsage(_ platform: Platform, at now: Date = .now) {
        guard let start = visitStarts[platform] else { return }
        browserUsage.add(platform: platform, from: start, to: now)
        browserUsage.prune(now: now)
        store.browserUsage = browserUsage
        visitStarts[platform] = now
    }

    /// Time in the platform's browser today, including the visit in progress.
    func usedToday(_ platform: Platform, at now: Date = .now) -> TimeInterval {
        let current = visitStarts[platform].map { now.timeIntervalSince(max($0, Calendar.current.startOfDay(for: now))) } ?? 0
        return browserUsage.seconds(platform: platform, on: now) + max(current, 0)
    }

    func browserAccess(_ platform: Platform, at now: Date = .now) -> BrowserAccess {
        BrowserAccess.evaluate(dailyLimitMinutes: screenTime(for: platform).dailyLimitMinutes,
                               usedToday: usedToday(platform, at: now),
                               focus: lockPolicy.browserFocus(at: now), at: now)
    }

    /// Leaving the app stops the clock on any open browser.
    private func pauseVisits() {
        for platform in visitStarts.keys { recordUsage(platform) }
        visitStarts = [:]
    }

    /// Coming back with a browser still open starts its clock again.
    private func resumeVisit() {
        if let platform = openPlatform, visitStarts[platform] == nil { visitStarts[platform] = .now }
    }

    // MARK: Deep links

    /// The shield opened the app directly (`ShieldHandoff`): open the platform it was for.
    /// Read once; a stale handoff is dropped.
    func consumeShieldHandoff() {
        guard let handoff = store.shieldHandoff else { return }
        store.shieldHandoff = nil
        guard handoff.isFresh() else { return }
        // From a platform's lock screen (the app or its website): open it in Social Rewind once the break starts.
        if handoff.intent == .focusBreak { return requestFocusBreak(reopening: handoff.platform.flatMap { $0.isAvailable ? $0 : nil }) }
        guard let platform = handoff.platform else { return }
        switch handoff.intent {
        case .openBrowser: handle(url: DeepLink.open(platform).url)
        case .postMode: requestPostMode(platform)
        case .focusBreak: break
        }
    }

    func handle(url: URL) {
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .open(let platform):
            guard platform.isAvailable, onboardingComplete else { return }
            openPlatform = platform
        }
    }

    // MARK: Screen Time

    /// Picking an app where none was picked is stricter; swapping one out could unlock it.
    func setSelection(_ selection: FamilyActivitySelection, for platform: Platform) {
        let old = selections[platform]
        let loosens = !(old?.applicationTokens.isEmpty ?? true) && old != selection
        guarded(loosens: loosens, "Changing which app is locked needs your settings PIN.",
                undo: { $0.selections[platform] = old }) { model in
            model.selections[platform] = selection
            model.store.setSelection(selection, for: platform)
            model.syncSchedules()
            model.applyShields()
        }
    }

    func setLocked(_ locked: Bool, for platform: Platform) {
        let wasLocked = lockedPlatforms.contains(platform)
        guarded(loosens: wasLocked && !locked, "Unlocking \(platform.displayName) needs your settings PIN.",
                undo: { $0.lockedPlatforms = $0.lockedPlatforms }) { model in
            if locked { model.lockedPlatforms.insert(platform) } else { model.lockedPlatforms.remove(platform) }
            model.store.setLocked(locked, for: platform)
            model.applyShields()
        }
    }

    /// Writes the shield from the saved state (`ShieldState.apply`), after dropping ended unlocks.
    func applyShields() {
        refreshShields()
        Task { await refreshNotificationPermission() }
    }

    private func refreshShields(at now: Date = .now) {
        let live = LockPolicy.pruned(temporaryUnlocks, at: now)
        if live != temporaryUnlocks { saveUnlocks(live, at: now) }
        if let pause = focusBreak, pause.end <= now {
            focusBreak = nil
            store.focusBreak = nil
        }
        guard BuildFeatures.screenTime else { return }
        ShieldState.apply(from: store, at: now)
    }

    /// Every change to the unlocks goes through here, so a post-mode session that ends (on time,
    /// early, or replaced) is added to `postModeUsage` exactly once.
    private func saveUnlocks(_ unlocks: [TemporaryUnlock], at now: Date = .now) {
        let finished = temporaryUnlocks.filter { $0.reason == .postMode && !unlocks.contains($0) }
        if !finished.isEmpty {
            for session in finished {
                postModeUsage.add(platform: session.platform, from: session.start, to: min(session.end, now))
            }
            postModeUsage.prune(now: now)
            store.postModeUsage = postModeUsage
        }
        temporaryUnlocks = unlocks
        store.temporaryUnlocks = unlocks
    }

    var lockPolicy: LockPolicy {
        LockPolicy(lockedPlatforms: lockedPlatforms, screenTime: screenTime, focus: focus, focusBreak: focusBreak,
                   unlocks: temporaryUnlocks, postModeUsage: postModeUsage)
    }

    func screenTime(for platform: Platform) -> PlatformScreenTime { screenTime[platform] ?? PlatformScreenTime() }

    /// Saves a platform's Screen Time settings, asking for the PIN first when `loosens`.
    private func updateScreenTime(for platform: Platform, loosens: Bool, _ reason: String,
                                  _ mutate: (inout PlatformScreenTime) -> Void) {
        let old = screenTime(for: platform)
        var new = old
        mutate(&new)
        guard new != old else { return }
        guarded(loosens: loosens, reason, undo: { $0.screenTime[platform] = old }) { model in
            model.screenTime[platform] = new
            model.store.setScreenTime(new, for: platform)
            model.syncSchedules()
            model.applyShields()
        }
    }

    /// Turning post mode on or lengthening it needs the PIN; turning it off or shortening it doesn't.
    func setPostMode(_ settings: PostModeSettings, for platform: Platform) {
        let old = screenTime(for: platform).postMode
        updateScreenTime(for: platform, loosens: Loosening.postMode(from: old, to: settings),
                         "Turning on post mode, or making it longer, needs your settings PIN.") {
            $0.postMode = settings
        }
    }

    /// Adding or lowering a daily limit is free; raising or removing one needs the PIN.
    func setDailyLimit(_ minutes: Int, for platform: Platform) {
        let old = screenTime(for: platform).dailyLimitMinutes
        updateScreenTime(for: platform, loosens: Loosening.dailyLimit(from: old, to: minutes),
                         "Raising or removing \(platform.displayName)'s daily limit needs your settings PIN.") {
            $0.dailyLimitMinutes = minutes
        }
    }

    /// Adding a window, or making one longer, needs the PIN; removing or shortening one doesn't.
    func setUnlockWindows(_ windows: [WeeklyWindow], for platform: Platform) {
        let old = screenTime(for: platform).unlockWindows
        updateScreenTime(for: platform, loosens: Loosening.unlockWindows(from: old, to: windows),
                         "Adding unlock time for \(platform.displayName) needs your settings PIN.") {
            $0.unlockWindows = windows
        }
    }

    // MARK: Focus schedules

    /// Saves focus schedules. Adding, turning on and lengthening are free; turning off, shortening,
    /// moving or deleting an enabled schedule needs the PIN (`Loosening.focus`).
    func setFocus(_ new: FocusSettings) {
        let old = focus
        guard new != old else { return }
        guarded(loosens: Loosening.focus(from: old, to: new), "Turning off, shortening or deleting a focus schedule needs your settings PIN.",
                undo: { $0.focus = old }) { model in
            model.focus = new
            model.store.focus = new
            model.syncSchedules()
            model.applyShields()
        }
    }

    /// Turns a schedule on or off.
    func setFocusEnabled(_ enabled: Bool, for id: UUID) {
        var new = focus
        guard let index = new.schedules.firstIndex(where: { $0.id == id }) else { return }
        new.schedules[index].enabled = enabled
        setFocus(new)
    }

    /// Adds or replaces a schedule and its extra apps together, so one PIN covers both. Taking apps
    /// out of an enabled schedule needs the PIN too.
    func saveFocusSchedule(_ schedule: FocusSchedule, extraApps: FamilyActivitySelection) {
        var new = focus
        if let index = new.schedules.firstIndex(where: { $0.id == schedule.id }) {
            new.schedules[index] = schedule
        } else {
            new.schedules.append(schedule)
        }
        let oldApps = focusSelections[schedule.id] ?? FamilyActivitySelection()
        let wasEnabled = focus.schedule(schedule.id)?.enabled == true
        let removesApps = wasEnabled && (Loosening.removesAny(from: oldApps.applicationTokens, to: extraApps.applicationTokens)
            || Loosening.removesAny(from: oldApps.categoryTokens, to: extraApps.categoryTokens)
            || Loosening.removesAny(from: oldApps.webDomainTokens, to: extraApps.webDomainTokens))
        let oldFocus = focus
        guarded(loosens: removesApps || Loosening.focus(from: oldFocus, to: new),
                "Shortening a focus schedule, or taking apps out of it, needs your settings PIN.",
                undo: { $0.focus = oldFocus }) { model in
            model.focusSelections[schedule.id] = extraApps
            model.store.setFocusSelection(extraApps, for: schedule.id)
            model.focus = new
            model.store.focus = new
            model.syncSchedules()
            model.applyShields()
        }
    }

    func deleteFocusSchedule(_ id: UUID) {
        var new = focus
        new.schedules.removeAll { $0.id == id }
        let old = focus
        guarded(loosens: Loosening.focus(from: old, to: new), "Deleting a focus schedule needs your settings PIN.",
                undo: { $0.focus = old }) { model in
            model.focus = new
            model.store.focus = new
            model.focusSelections[id] = nil
            model.store.setFocusSelection(nil, for: id)
            model.syncSchedules()
            model.applyShields()
        }
    }

    /// Whether these schedules would still fit Screen Time's activity limit.
    func focusFits(_ new: FocusSettings) -> Bool {
        plannedActivities(screenTime: screenTime, focus: new).count <= ActivityPlan.maxRepeating
    }

    /// Asks for the PIN, then starts a break. Always asks, even just after the PIN was entered, and
    /// needs a PIN to exist. A browser showing "Work until 5:00 PM" closes first (the PIN sheet
    /// can't show over it) and opens again once the break starts.
    func requestFocusBreak(reopening platform: Platform? = nil) {
        guard settingsPin != nil, lockPolicy.canStartBreak(at: .now) else { return }
        let name = lockPolicy.focusSession(at: .now)?.name ?? "focus"
        let reason = "A \(FocusSettings.breakMinutes)-minute break from \(name) opens Social Rewind and the apps it locks. The \(Platform.instagram.displayName) app and post mode stay locked."
        let ask = { [weak self] in
            self?.requirePin(reason) { model in
                guard model.startFocusBreak() else { return }
                if let platform { model.openPlatform = platform }
            }
        }
        if openPlatform != nil {
            openPlatform = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                ask()
            }
        } else {
            ask()
        }
    }

    /// Whether a break could be asked for now (a session runs, none is on, and there's a PIN).
    var canRequestFocusBreak: Bool { settingsPin != nil && lockPolicy.canStartBreak(at: .now) }

    /// Starts the Screen Time activities that end the break first, and takes no break if none starts.
    @discardableResult
    private func startFocusBreak(at now: Date = .now) -> Bool {
        guard let session = lockPolicy.focusSession(at: now), lockPolicy.canStartBreak(at: now) else { return false }
        let pause = FocusBreak.starting(at: now, sessionEnd: session.end)
        let minutes = Int((pause.end.timeIntervalSince(now) / 60).rounded(.up))
        let schedule = PostModeSchedule(start: now, minutes: minutes)
        var started = false
        do {
            try ActivityScheduler.startOneOff(FocusBreak.activity, from: schedule.main.start, to: schedule.main.end)
            started = true
        } catch {
            log.error("Focus break interval not started: \(error.localizedDescription, privacy: .public)")
        }
        if let backup = schedule.backup {
            do {
                try ActivityScheduler.startOneOff(FocusBreak.backupActivity, from: backup.start, to: backup.end)
                started = true
            } catch {
                log.error("Focus break backup not started: \(error.localizedDescription, privacy: .public)")
            }
        }
        guard started || !BuildFeatures.screenTime else { return false }
        focusBreak = pause
        store.focusBreak = pause
        applyShields()
        FocusBreakNotifications.schedule(name: session.name, end: pause.end, now: now)
        return true
    }

    /// Ends a break early. Never needs the PIN.
    func endFocusBreak() {
        ActivityScheduler.stop([FocusBreak.activity, FocusBreak.backupActivity])
        FocusBreakNotifications.cancel()
        focusBreak = nil
        store.focusBreak = nil
        applyShields()
    }

    /// The repeating Screen Time activities the current settings need.
    private func plannedActivities(screenTime: [Platform: PlatformScreenTime], focus: FocusSettings) -> [RepeatingActivity] {
        ActivityPlan.repeating(screenTime: screenTime, focus: focus, platforms: Set(Platform.allCases.filter(hasApp)))
    }

    /// Whether these windows would still fit Screen Time's activity limit.
    func unlockWindowsFit(_ windows: [WeeklyWindow], for platform: Platform) -> Bool {
        var proposed = screenTime
        proposed[platform, default: PlatformScreenTime()].unlockWindows = windows
        return plannedActivities(screenTime: proposed, focus: focus).count <= ActivityPlan.maxRepeating
    }

    /// Registers the schedules' Screen Time activities. Without `force`, only when what's monitored
    /// doesn't match (on launch).
    func syncSchedules(force: Bool = true) {
        guard BuildFeatures.screenTime else { return }
        let planned = plannedActivities(screenTime: screenTime, focus: focus)
        if !force, ActivityScheduler.isInSync(planned, prefixes: ActivityPlan.repeatingPrefixes) { return }
        let errors = ActivityScheduler.sync(planned, replacing: ActivityPlan.repeatingPrefixes)
        if let error = errors.first {
            log.error("Schedules not registered: \(error.localizedDescription, privacy: .public)")
            scheduleProblem = "Screen Time didn't accept every schedule (\(error.localizedDescription)). Try fewer unlock times or focus schedules."
        } else {
            scheduleProblem = nil
        }
    }

    /// Whether the platform's native app is picked at all.
    func hasApp(_ platform: Platform) -> Bool { !(selections[platform]?.applicationTokens.isEmpty ?? true) }

    /// The platform's lock state right now, or nil when this build or selection can't lock it.
    func lockStatus(for platform: Platform, at now: Date = .now) -> LockStatus? {
        guard BuildFeatures.screenTime, hasApp(platform) else { return nil }
        return lockPolicy.status(for: platform, at: now)
    }

    /// Whether the platform's native app is shielded right now.
    func isAppLocked(_ platform: Platform) -> Bool { lockStatus(for: platform)?.isLocked == true }

    /// Platforms unlocked right now so a login can be approved in their app.
    var signInUnlocks: Set<Platform> {
        Set(temporaryUnlocks.filter { $0.reason == .signIn && $0.isActive(at: .now) }.map(\.platform))
    }

    /// Unlocks the native app so a login can be approved there. Starts the Screen Time backstop
    /// first and stays locked if that fails. Callers check the settings PIN first.
    func unlockForSignIn(_ platform: Platform) -> Bool {
        let now = Date.now
        // A focus session outranks every unlock, so the app would stay shielded anyway.
        guard isAppLocked(platform), lockPolicy.focusSession(at: now) == nil else { return false }
        let end = now.addingTimeInterval(16 * 60) // Screen Time intervals must be at least 15 minutes long.
        do {
            try ActivityScheduler.startOneOff(ShieldState.signInActivity(for: platform), from: now, to: end)
        } catch {
            log.error("Sign-in unlock not started: \(error.localizedDescription, privacy: .public)")
            return false
        }
        saveUnlocks(temporaryUnlocks + [TemporaryUnlock(platform: platform, reason: .signIn, start: now, end: end)])
        applyShields()
        return true
    }

    // MARK: Post mode

    func canStartPostMode(_ platform: Platform, at now: Date = .now) -> Bool {
        BuildFeatures.screenTime && hasApp(platform) && lockPolicy.canStartPostMode(for: platform, at: now)
    }

    func activePostMode(_ platform: Platform, at now: Date = .now) -> TemporaryUnlock? {
        temporaryUnlocks.first { $0.platform == platform && $0.reason == .postMode && $0.isActive(at: now) }
    }

    /// Time in post mode today, including the session in progress.
    func postModeUsedToday(_ platform: Platform, at now: Date = .now) -> TimeInterval {
        lockPolicy.postModeUsedToday(for: platform, at: now)
    }

    /// What's left of today's post-mode allowance, or nil without one.
    func postModeRemaining(_ platform: Platform, at now: Date = .now) -> TimeInterval? {
        lockPolicy.postModeRemaining(for: platform, at: now)
    }

    /// How long a session started now would last (shortened to what's left of the allowance).
    func postModeSessionMinutes(_ platform: Platform, at now: Date = .now) -> Int? {
        guard BuildFeatures.screenTime, hasApp(platform) else { return nil }
        return lockPolicy.postModeSessionMinutes(for: platform, at: now)
    }

    /// Shows the countdown (from Home or the shield's secondary button). Closes the browser first:
    /// both are full-screen covers.
    func requestPostMode(_ platform: Platform) {
        guard onboardingComplete, canStartPostMode(platform) else { return }
        openPlatform = nil
        postModeCountdown = platform
    }

    /// Unlocks the native app for the platform's post-mode time limit, once the countdown has run.
    /// Starts the Screen Time activities that re-lock it first, and stays locked if none starts.
    func startPostMode(_ platform: Platform) -> Bool {
        guard canStartPostMode(platform) else { return false }
        let now = Date.now
        guard let minutes = postModeSessionMinutes(platform, at: now) else { return false }
        let schedule = PostModeSchedule(start: now, minutes: minutes)
        var started = false
        do {
            try ActivityScheduler.startOneOff(PostModeSchedule.activity(for: platform), from: schedule.main.start, to: schedule.main.end)
            started = true
        } catch {
            log.error("Post mode interval not started: \(error.localizedDescription, privacy: .public)")
        }
        if let backup = schedule.backup {
            do {
                try ActivityScheduler.startOneOff(PostModeSchedule.backupActivity(for: platform), from: backup.start, to: backup.end)
                started = true
            } catch {
                log.error("Post mode backup not started: \(error.localizedDescription, privacy: .public)")
            }
        }
        guard started else { return false }
        let others = temporaryUnlocks.filter { !($0.platform == platform && $0.reason == .postMode) }
        saveUnlocks(others + [TemporaryUnlock(platform: platform, reason: .postMode, start: now, end: schedule.end)])
        applyShields()
        PostModeNotifications.schedule(for: platform, minutes: minutes, end: schedule.end, now: now)
        return true
    }

    /// Ends a post-mode session early. Never needs the PIN.
    func endPostMode(_ platform: Platform) {
        ActivityScheduler.stop([PostModeSchedule.activity(for: platform), PostModeSchedule.backupActivity(for: platform)])
        PostModeNotifications.cancel(for: platform)
        saveUnlocks(temporaryUnlocks.filter { !($0.platform == platform && $0.reason == .postMode) })
        applyShields()
    }

    /// Coming back to Social Rewind ends every sign-in unlock: the login has been approved or abandoned.
    private func endSignInUnlocks() {
        let ending = temporaryUnlocks.filter { $0.reason == .signIn }
        guard !ending.isEmpty else { return }
        ActivityScheduler.stop(ending.map { ShieldState.signInActivity(for: $0.platform) })
        saveUnlocks(temporaryUnlocks.filter { $0.reason != .signIn })
    }

    /// A cold launch: the user is back in Social Rewind.
    func appLaunched() {
        endSignInUnlocks()
        syncSchedules(force: false)
        refreshShields()
    }

    func appDidEnterBackground() {
        wasInBackground = true
        lockSettings()
        pauseVisits()
    }

    /// Re-evaluates the shield on every return (an unlock may have ended while away). Coming back
    /// from the background also ends any sign-in unlock.
    func appDidBecomeActive() {
        applyDuePinReset()
        consumeShieldHandoff()
        Task { await refreshNotificationPermission() }
        if wasInBackground {
            wasInBackground = false
            endSignInUnlocks()
        }
        resumeVisit()
        refreshShields()
    }

    /// At least one platform's native app is actually shielded.
    var hasActiveLocks: Bool {
        BuildFeatures.screenTime && lockedPlatforms.contains { hasApp($0) }
    }

    /// Asks for notification permission once an app is locked, if it was never asked (e.g. after
    /// onboarding on a build without Screen Time), then records whether it's allowed.
    func refreshNotificationPermission() async {
        var status = await Self.notificationStatus()
        if status == .notDetermined, hasActiveLocks, onboardingComplete {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            status = await Self.notificationStatus()
        }
        notificationsAllowed = [.authorized, .provisional, .ephemeral].contains(status)
    }

    /// Off the main actor, so the non-Sendable `UNNotificationSettings` never crosses actors
    /// (older SDKs reject that); only the Sendable status comes back.
    private nonisolated static func notificationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    // MARK: Rule refresh (opt-in, docs/decisions/0002)

    func refreshRulesIfNeeded(force: Bool = false) async {
        guard developer.autoUpdateRules else { return }
        if !force, let last = lastRuleRefresh, Date.now.timeIntervalSince(last) < RuleRefresher.minimumInterval { return }
        var messages: [String] = []
        for (platform, current) in rulePacks {
            switch await RuleRefresher().refresh(platform, current: current) {
            case .updated(let pack):
                rulePacks[platform] = pack
                messages.append("\(platform.displayName): updated to r\(pack.pack.revision)")
            case .upToDate:
                messages.append("\(platform.displayName): up to date")
            case .failed(let reason):
                messages.append("\(platform.displayName): \(reason)")
            }
        }
        lastRuleRefresh = .now
        store.lastRuleRefresh = lastRuleRefresh
        ruleRefreshStatus = messages.joined(separator: "\n")
    }
}

/// A loosening change held until the settings PIN is entered.
struct PinPrompt: Identifiable {
    let id = UUID()
    let reason: String
    let action: @MainActor () -> Void
}
