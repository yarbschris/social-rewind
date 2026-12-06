import FamilyControls
import RewindCore
import SwiftUI

/// Everything about locking one platform's native app, inside that platform's settings: Screen Time
/// access, which app, the lock itself, unlock times and post mode.
struct AppLockSection: View {
    @Environment(AppModel.self) private var model
    let platform: Platform
    @State private var screenTimeStatus = AuthorizationCenter.shared.authorizationStatus

    var body: some View {
        let hasApp = model.hasApp(platform)
        let locked = hasApp && model.lockedPlatforms.contains(platform)
        SectionCard(title: "\(platform.displayName) app", footer: footer(hasApp: hasApp, locked: locked)) {
            // Someone who finished onboarding on a build without Screen Time never granted it.
            if screenTimeStatus != .approved {
                ActionRow(title: "Allow Screen Time access", titleColor: .accentColor) {
                    Task {
                        try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
                    }
                }
                RowDivider()
            }
            // Locking does nothing until the app itself is picked, so don't show it as on.
            ToggleRow(title: "Lock \(platform.displayName)", subtitle: "Screen Time blocks the app", isOn: Binding(
                get: { locked },
                set: { model.setLocked($0, for: platform) }))
                .disabled(!hasApp)
            RowDivider()
            AppPickerRow(platform: platform)
                .padding(.vertical, 12)
            if locked {
                RowDivider()
                NavigationRow(title: "Unlock times", value: unlockTimesSummary) { UnlockWindowsView(platform: platform) }
                RowDivider()
                PostModeControls(platform: platform)
            }
        }
    }

    private func footer(hasApp: Bool, locked: Bool) -> String? {
        if screenTimeStatus != .approved {
            return "Social Rewind needs Screen Time access to lock apps. Everything stays on your phone."
        } else if !hasApp {
            return "Select the \(platform.displayName) app first. Until then it isn't locked, and you can still open it as usual."
        } else if locked {
            return "Locked all day, except at its unlock times and in post mode."
        }
        return nil
    }

    private var unlockTimesSummary: String {
        let windows = model.screenTime(for: platform).unlockWindows
        switch windows.count {
        case 0: return "None"
        case 1: return LockCopy.range(windows[0])
        default: return "\(windows.count) times"
        }
    }
}

/// Shows the picked app and lets the user re-pick it. Requires at least one app token.
/// Also used by onboarding, so its colours come from the surrounding style.
struct AppPickerRow: View {
    @Environment(AppModel.self) private var model
    let platform: Platform
    @State private var showPicker = false
    @State private var draft = FamilyActivitySelection()
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let tokens = model.selections[platform]?.applicationTokens, !tokens.isEmpty {
                ForEach(Array(tokens), id: \.self) { token in
                    Label(token)
                }
            } else {
                Text("No app selected").foregroundStyle(.secondary)
            }
            if let websites = model.selections[platform]?.webDomainTokens, !websites.isEmpty {
                ForEach(Array(websites), id: \.self) { token in
                    Label(token)
                }
            } else if model.hasApp(platform), let host = platform.origin.host {
                Text("Tip: also select \(host.replacingOccurrences(of: "www.", with: "")) under Websites to lock it in Safari.")
                    .font(AppFont.caption).foregroundStyle(.secondary)
            }
            Button(model.selections[platform] == nil ? "Select \(platform.displayName)" : "Change selected app") {
                draft = model.selections[platform] ?? FamilyActivitySelection()
                showPicker = true
            }
            .font(AppFont.text(15, .semibold))
            .tint(.accentColor)
            if let problem {
                Text(problem).font(AppFont.caption).foregroundStyle(.red)
            }
        }
        .font(AppFont.body)
        .frame(maxWidth: .infinity, alignment: .leading)
        .familyActivityPicker(isPresented: $showPicker, selection: $draft)
        .onChange(of: draft) { _, selection in
            problem = Self.problem(with: selection, platform: platform)
            if problem == nil { model.setSelection(selection, for: platform) }
        }
    }

    /// The app is required: a category or a website alone wouldn't lock it. Websites picked with it
    /// (instagram.com) are locked in Safari under the same rules.
    static func problem(with selection: FamilyActivitySelection, platform: Platform) -> String? {
        if selection.applicationTokens.isEmpty {
            return "Select the \(platform.displayName) app itself (not only a category or website)."
        }
        if selection.applicationTokens.count > 1 {
            return "Select only the \(platform.displayName) app."
        }
        return nil
    }
}

/// Post mode's switch, session length and daily allowance. Turning it on, lengthening a session, or
/// raising or removing the allowance asks for the PIN; the opposite never does.
private struct PostModeControls: View {
    @Environment(AppModel.self) private var model
    let platform: Platform

    var body: some View {
        let settings = model.screenTime(for: platform).postMode
        ToggleRow(title: "Post mode", subtitle: "Open the real app for a while, from Home or the lock screen.",
                  isOn: binding(\.enabled))
        if settings.enabled {
            RowDivider()
            MenuPickerRow(title: "Session length", selection: binding(\.minutes),
                          options: PostModeSettings.durations.map { ("\($0) min", $0) })
            RowDivider()
            MenuPickerRow(title: "Daily allowance", selection: binding(\.dailyAllowanceMinutes),
                          options: PostModeSettings.dailyAllowances.map { ($0 == 0 ? "Off" : "\($0) min", $0) })
            RowDivider()
            // The real time, not the tick's (see PlatformCard).
            TimelineView(.everyMinute) { _ in
                let used = Int(model.postModeUsedToday(platform, at: .now) / 60)
                ValueRow(title: "Post mode used today",
                         value: settings.dailyAllowanceMinutes > 0 ? "\(used) of \(settings.dailyAllowanceMinutes) min" : "\(used) min")
            }
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<PostModeSettings, T>) -> Binding<T> {
        Binding(
            get: { model.screenTime(for: platform).postMode[keyPath: keyPath] },
            set: { value in
                var new = model.screenTime(for: platform).postMode
                new[keyPath: keyPath] = value
                model.setPostMode(new, for: platform)
            }
        )
    }
}
