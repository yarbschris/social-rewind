import ManagedSettings
import ManagedSettingsUI
import RewindCore
import UIKit

/// The screen iOS shows when the user opens a shielded app (e.g. Instagram).
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName, platform: platform(of: application))
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: application.localizedDisplayName, platform: platform(of: application))
    }

    private func platform(of application: Application) -> Platform? {
        application.token.flatMap { SharedStore().platform(for: $0) }
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(appName: webDomain.domain, platform: platform(of: webDomain))
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(appName: webDomain.domain, platform: platform(of: webDomain))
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

    private func make(appName: String?, platform: Platform? = nil) -> ShieldConfiguration {
        let name = appName ?? "This app"
        let now = Date.now
        let policy = ShieldState.policy()
        if let session = policy.focusSession(at: now) {
            return focus(session, appName: name, platform: platform, onBreak: policy.activeBreak(at: now))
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
    private func focus(_ session: FocusSettings.Session, appName: String, platform: Platform?,
                       onBreak: FocusBreak?) -> ShieldConfiguration {
        let until = LockCopy.moment(session.end)
        // On a break only the platforms' own apps are still shielded: their filtered view is open.
        if let onBreak, let platform {
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThickMaterial,
                backgroundColor: .systemBackground,
                icon: Self.icon,
                title: ShieldConfiguration.Label(text: "Locked by \(session.name)", color: .label),
                subtitle: ShieldConfiguration.Label(
                    text: "On a break until \(LockCopy.moment(onBreak.end)). Open \(platform.displayName) in Social Rewind; the app itself stays locked until \(until).",
                    color: .secondaryLabel),
                primaryButtonLabel: ShieldConfiguration.Label(text: "Open in Social Rewind", color: Self.buttonTextColor),
                primaryButtonBackgroundColor: Self.buttonColor,
                secondaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: .label))
        }
        // Breaks need the settings PIN; without one, only Close.
        let canBreak = SharedStore().settingsPin != nil && onBreak == nil
        let breakNote = canBreak ? " A break needs your PIN." : ""
        let subtitle = platform.map { "Until \(until). \($0.displayName) in Social Rewind is paused too.\(breakNote)" }
            ?? "\(appName) is in your \(session.name) schedule until \(until).\(breakNote)"
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: .systemBackground,
            icon: Self.icon,
            title: ShieldConfiguration.Label(text: "Locked by \(session.name)", color: .label),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: .secondaryLabel),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Close", color: Self.buttonTextColor),
            primaryButtonBackgroundColor: Self.buttonColor,
            secondaryButtonLabel: canBreak ? ShieldConfiguration.Label(text: "Take a break", color: .label) : nil)
    }
}
