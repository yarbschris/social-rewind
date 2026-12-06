import Foundation
import FamilyControls
import ManagedSettings
import RewindCore

/// Shield state that both the app and the Screen Time extensions need.
enum ShieldState {
    /// The named ManagedSettingsStore holding Social Rewind's shields. A computed property:
    /// ManagedSettingsStore.Name isn't Sendable, so it can't be a static let under Swift 6.
    static var storeName: ManagedSettingsStore.Name { ManagedSettingsStore.Name("socialRewind") }

    /// DeviceActivity names for "unlock to approve a sign-in" are this prefix plus the platform.
    static let signInActivityPrefix = "signin."

    static func signInActivity(for platform: Platform) -> String { signInActivityPrefix + platform.rawValue }

    /// `ShieldActionResponse.openParentalControlsApp` (ADR 0009), documented by Apple but not in the
    /// iOS 26.2 SDK's Swift interface, so it can't be named here. nil on iOS versions that don't know it.
    /// Swap in the named case once the project builds with an SDK that has it.
    static var openAppResponse: ShieldActionResponse? { ShieldActionResponse(rawValue: 3) }

    /// The lock policy, from what's saved in the App Group.
    static func policy(from store: SharedStore = SharedStore()) -> LockPolicy {
        LockPolicy(lockedPlatforms: Set(Platform.allCases.filter { store.isLocked($0) }),
                   screenTime: Dictionary(uniqueKeysWithValues: Platform.allCases.map { ($0, store.screenTime(for: $0)) }),
                   sleep: store.sleep,
                   unlocks: store.temporaryUnlocks,
                   postModeUsage: store.postModeUsage)
    }

    /// The only function that writes the shield. The app calls it after every change and when it
    /// becomes active; the DeviceActivityMonitor extension calls it on every interval start and end,
    /// whichever activity fired. Both read the same saved state, so they always agree.
    static func apply(from store: SharedStore = SharedStore(), at now: Date = .now) {
        let policy = policy(from: store)
        var apps = Set<ApplicationToken>()
        var websites = Set<WebDomainToken>()
        for platform in Platform.allCases where policy.status(for: platform, at: now).isLocked {
            let selection = store.selection(for: platform)
            apps.formUnion(selection?.applicationTokens ?? [])
            // Websites picked with the app (instagram.com) follow the same rules. On device, a block
            // of instagram.com stopped Safari but not Social Rewind's own web view (ADR 0015).
            // Other browsers aren't covered.
            websites.formUnion(selection?.webDomainTokens ?? [])
        }
        let managed = ManagedSettingsStore(named: storeName)
        managed.shield.applications = apps.isEmpty ? nil : apps
        managed.shield.webDomains = websites.isEmpty ? nil : websites
    }
}
