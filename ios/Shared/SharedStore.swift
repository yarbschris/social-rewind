import Foundation
import FamilyControls
import ManagedSettings
import RewindCore

/// The App Group shared by the app and its Screen Time extensions.
/// Comes from the `SRAppGroupIdentifier` Info.plist key (set from `SR_APP_GROUP`
/// in ios/Config/Base.xcconfig), so forks can use their own group.
enum AppGroup {
    static var identifier: String {
        (Bundle.main.object(forInfoDictionaryKey: "SRAppGroupIdentifier") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "group.app.socialrewind"
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}

/// On-device persistence in App Group UserDefaults. Nothing here ever leaves the device.
///
/// Not thread-safe by design: the app uses it from the main actor, and each extension
/// invocation creates its own instance.
final class SharedStore {
    private enum Key {
        static let onboardingComplete = "onboardingComplete"
        static let reminders = "reminders"
        static let developer = "developer"
        static let stats = "stats"
        static let browserUsage = "browserUsage"
        static let postModeUsage = "postModeUsage"
        static let blockStats = "blockStats"
        static let sleep = "sleep"
        static let lastRuleRefresh = "lastRuleRefresh"
        static let settingsPin = "settingsPin"
        static let shieldHandoff = "shieldHandoff"
        static let temporaryUnlocks = "temporaryUnlocks"
        static func settings(_ p: Platform) -> String { "settings.\(p.rawValue)" }
        static func selection(_ p: Platform) -> String { "selection.\(p.rawValue)" }
        static func locked(_ p: Platform) -> String { "locked.\(p.rawValue)" }
        static func username(_ p: Platform) -> String { "username.\(p.rawValue)" }
        static func screenTime(_ p: Platform) -> String { "screenTime.\(p.rawValue)" }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults? = UserDefaults(suiteName: AppGroup.identifier)) {
        self.defaults = defaults ?? .standard
    }

    // MARK: Onboarding

    var onboardingComplete: Bool {
        get { defaults.bool(forKey: Key.onboardingComplete) }
        set { defaults.set(newValue, forKey: Key.onboardingComplete) }
    }

    // MARK: Settings

    func settings(for platform: Platform) -> PlatformSettings? { load(Key.settings(platform)) }
    func setSettings(_ settings: PlatformSettings, for platform: Platform) { save(settings, Key.settings(platform)) }

    var reminders: ReminderSettings {
        get { load(Key.reminders) ?? ReminderSettings() }
        set { save(newValue, Key.reminders) }
    }

    var developer: DeveloperSettings {
        get { load(Key.developer) ?? DeveloperSettings() }
        set { save(newValue, Key.developer) }
    }

    func username(for platform: Platform) -> String? { defaults.string(forKey: Key.username(platform)) }
    func setUsername(_ username: String?, for platform: Platform) { defaults.set(username, forKey: Key.username(platform)) }

    var lastRuleRefresh: Date? {
        get { defaults.object(forKey: Key.lastRuleRefresh) as? Date }
        set { defaults.set(newValue, forKey: Key.lastRuleRefresh) }
    }

    /// The optional PIN guarding changes that loosen restrictions (salted hash, never the PIN).
    /// It lives here rather than in the Keychain on purpose: deleting the app should clear it.
    var settingsPin: SettingsPin? {
        get { load(Key.settingsPin) }
        set {
            if let newValue { save(newValue, Key.settingsPin) } else { defaults.removeObject(forKey: Key.settingsPin) }
        }
    }

    // MARK: Stats

    var stats: ViewStats {
        get { load(Key.stats) ?? ViewStats() }
        set { save(newValue, Key.stats) }
    }

    /// Time spent in each filtered browser per day (daily limits).
    var browserUsage: BrowserUsage {
        get { load(Key.browserUsage) ?? BrowserUsage() }
        set { save(newValue, Key.browserUsage) }
    }

    /// Blocked visits per day and category ("Kept out" in Stats).
    var blockStats: BlockStats {
        get { load(Key.blockStats) ?? BlockStats() }
        set { save(newValue, Key.blockStats) }
    }

    /// Time spent in post mode per day (finished sessions; the running one is added live).
    var postModeUsage: BrowserUsage {
        get { load(Key.postModeUsage) ?? BrowserUsage() }
        set { save(newValue, Key.postModeUsage) }
    }

    // MARK: Screen Time

    /// The app(s) the user picked for a platform in FamilyActivityPicker. Tokens are opaque.
    func selection(for platform: Platform) -> FamilyActivitySelection? { load(Key.selection(platform)) }
    func setSelection(_ selection: FamilyActivitySelection?, for platform: Platform) {
        if let selection { save(selection, Key.selection(platform)) } else { defaults.removeObject(forKey: Key.selection(platform)) }
    }

    /// Whether the user wants this platform's native app shielded.
    func isLocked(_ platform: Platform) -> Bool {
        defaults.object(forKey: Key.locked(platform)) as? Bool ?? true
    }
    func setLocked(_ locked: Bool, for platform: Platform) { defaults.set(locked, forKey: Key.locked(platform)) }

    /// Which platform a shielded app token belongs to (used by the ShieldAction extension).
    func platform(for token: ApplicationToken) -> Platform? {
        Platform.allCases.first { selection(for: $0)?.applicationTokens.contains(token) == true }
    }

    /// Which platform a shielded website token belongs to.
    func platform(for webDomain: WebDomainToken) -> Platform? {
        Platform.allCases.first { selection(for: $0)?.webDomainTokens.contains(webDomain) == true }
    }

    /// Written by the ShieldAction extension right before it asks the system to open the app.
    var shieldHandoff: ShieldHandoff? {
        get { load(Key.shieldHandoff) }
        set {
            if let newValue { save(newValue, Key.shieldHandoff) } else { defaults.removeObject(forKey: Key.shieldHandoff) }
        }
    }

    /// Unlock windows (and later post mode) for a platform's native app.
    func screenTime(for platform: Platform) -> PlatformScreenTime { load(Key.screenTime(platform)) ?? PlatformScreenTime() }
    func setScreenTime(_ value: PlatformScreenTime, for platform: Platform) { save(value, Key.screenTime(platform)) }

    /// Sleep mode, for every platform.
    var sleep: SleepSettings {
        get { load(Key.sleep) ?? SleepSettings() }
        set { save(newValue, Key.sleep) }
    }

    /// Time-limited unlocks of native apps (sign-in). Written by the app only; the extensions read them.
    var temporaryUnlocks: [TemporaryUnlock] {
        get { load(Key.temporaryUnlocks) ?? [] }
        set { save(newValue, Key.temporaryUnlocks) }
    }

    // MARK: Coding

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
