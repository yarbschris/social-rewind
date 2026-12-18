import ManagedSettings
import ManagedSettingsUI
import RewindCore
import UIKit

/// The screen iOS shows when the user opens a shielded app (e.g. Instagram).
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName, platform: platform(of: application), app: application.token)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName, platform: platform(of: application), app: application.token)
    }

    private func platform(of application: Application) -> Platform? {
        application.token.flatMap { SharedStore().platform(for: $0) }
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(appName: webDomain.domain, platform: platform(of: webDomain), web: webDomain.token)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: webDomain.domain, platform: platform(of: webDomain), web: webDomain.token)
    }

    private func platform(of webDomain: WebDomain) -> Platform? {
        webDomain.token.flatMap { SharedStore().platform(for: $0) }
    }

    /// Fixed colours, not dynamic ones: inside the shield, .label and .systemBackground resolved to
    /// the same colour, so the primary button's text was invisible. The app icon's blue and cream.
    private static let buttonColor = BrandMark.ground
    private static let buttonTextColor = UIColor.white

    /// The app icon's mark on its blue tile.
    private static let icon = BrandMark.tileImage(side: 64)

    private func make(appName: String?, platform: Platform? = nil,
                      app: ApplicationToken? = nil, web: WebDomainToken? = nil) -> ShieldConfiguration {
        let name = appName ?? "This app"
        let now = Date.now
        let policy = ShieldState.policy()
        if let session = policy.focusSession(at: now) {
            return focus(session, appName: name, platform: platform, onBreak: policy.activeBreak(at: now),
                         owners: owners(of: app, web: web, in: session), isWebsite: web != nil)
        }
        let note = platform.flatMap { LockCopy.shieldNote(policy.status(for: $0, at: now), now: now) }
        // The secondary button starts post mode where it can (ShieldActionExtension); otherwise it closes.
        let postMinutes: Int? = platform.flatMap { platform in
            guard ShieldState.openAppResponse != nil else { return nil }
            // Shortened to what's left of the daily allowance; nil when it's used up.
            return policy.postModeSessionMinutes(for: platform, at: now)
        }
        let secondary = postMinutes.map { "Use \(name) for \($0) min" } ?? "Close"
        let subtitle = ["Open \(name) in Social Rewind, without the parts you blocked.", note]
            .compactMap { $0 }.joined(separator: " ")
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: .systemBackground,
            icon: Self.icon,
            title: ShieldConfiguration.Label(text: "Locked by Social Rewind", color: .label),
            subtitle: ShieldConfiguration.Label(
                text: subtitle,
                color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Open in Social Rewind", color: Self.buttonTextColor),
            primaryButtonBackgroundColor: Self.buttonColor,
            secondaryButtonLabel: ShieldConfiguration.Label(text: secondary, color: .label)
        )
    }

    /// During a focus session. The buttons are decided again when tapped (ShieldActionExtension),
    /// since this text can be a little out of date.
    /// The running schedules that picked this app or website. Empty when it's shielded through a
    /// category (no token to match): then every running schedule stands in.
    private func owners(of app: ApplicationToken?, web: WebDomainToken?, in session: FocusSettings.Session) -> [FocusSchedule] {
        let store = SharedStore()
        let matching = session.schedules.filter { schedule in
            guard let selection = store.focusSelection(for: schedule.id) else { return false }
            if let app, selection.applicationTokens.contains(app) { return true }
            if let web, selection.webDomainTokens.contains(web) { return true }
            return false
        }
        return matching.isEmpty ? session.schedules : matching
    }

    private func focus(_ session: FocusSettings.Session, appName: String, platform: Platform?,
                       onBreak: FocusBreak?, owners: [FocusSchedule], isWebsite: Bool) -> ShieldConfiguration {
        let until = LockCopy.moment(session.end)
        // A platform's website (instagram.com in Safari): one layout, on a break or not. Seen on
        // device: Safari kept the pre-break lock screen through a break, even in a new tab and
        // after ShieldState's redraw (until Safari was quit), while the app's own lock screen did update. So nothing here
        // may depend on the break. "Open in Social Rewind" asks for the PIN and takes a break, or
        // on a break opens the filtered view (`LockPolicy.shieldResponse`).
        if isWebsite, let platform {
            let hasPin = SharedStore().settingsPin != nil
            let breakNote = hasPin
                ? " During a break, \(platform.displayName) opens in Social Rewind. A break needs your PIN."
                : ""
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThickMaterial,
                backgroundColor: .systemBackground,
                icon: Self.icon,
                title: ShieldConfiguration.Label(text: "Locked by \(session.name)", color: .label),
                subtitle: ShieldConfiguration.Label(
                    text: "\(LockCopy.focus(session.label, until: session.end)). The website stays locked until then.\(breakNote)",
                    color: .secondaryLabel),
                primaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: Self.buttonTextColor),
                primaryButtonBackgroundColor: Self.buttonColor,
                secondaryButtonLabel: hasPin ? ShieldConfiguration.Label(text: "Open in Social Rewind", color: .label) : nil)
        }
        // On a break only the platforms' own apps are still shielded: their filtered view is open.
        // Close stays the primary button in every focus layout, as in the one below: iOS can keep
        // showing either layout after a break starts or ends, and the buttons act by position
        // (`LockPolicy.shieldResponse`).
        if let onBreak, let platform {
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThickMaterial,
                backgroundColor: .systemBackground,
                icon: Self.icon,
                title: ShieldConfiguration.Label(text: "Locked by \(session.name)", color: .label),
                subtitle: ShieldConfiguration.Label(
                    text: "On a break until \(LockCopy.moment(onBreak.end)). Open \(platform.displayName) in Social Rewind; the app itself stays locked until \(until).",
                    color: .secondaryLabel),
                primaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: Self.buttonTextColor),
                primaryButtonBackgroundColor: Self.buttonColor,
                secondaryButtonLabel: ShieldConfiguration.Label(text: "Open in Social Rewind", color: .label))
        }
        // Breaks need the settings PIN; without one, only Close.
        let canBreak = SharedStore().settingsPin != nil && onBreak == nil
        let breakNote = canBreak ? " A break needs your PIN." : ""
        let subtitle = platform.map { "\(LockCopy.focus(session.label, until: session.end)). \($0.displayName) in Social Rewind is paused too.\(breakNote)" }
            ?? extraAppText(appName: appName, session: session, owners: owners) + breakNote
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: .systemBackground,
            icon: Self.icon,
            title: ShieldConfiguration.Label(text: "Locked by \(platform == nil ? ownerNames(owners) : session.name)", color: .label),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: Self.buttonTextColor),
            primaryButtonBackgroundColor: Self.buttonColor,
            secondaryButtonLabel: canBreak ? ShieldConfiguration.Label(text: "Take a break", color: .label) : nil)
    }

    private func ownerNames(_ owners: [FocusSchedule]) -> String { owners.map(\.name).formatted(.list(type: .and)) }

    /// "TikTok is in your Work schedule until 5:00 PM." An extra app unlocks when the schedules
    /// that picked it end, which can be before the whole session does.
    private func extraAppText(appName: String, session: FocusSettings.Session, owners: [FocusSchedule]) -> String {
        let end = owners.compactMap { session.runningEnds[$0.id] }.max() ?? session.end
        let plural = owners.count > 1 ? "schedules" : "schedule"
        return "\(appName) is in your \(ownerNames(owners)) \(plural) until \(LockCopy.moment(end))."
    }
}
