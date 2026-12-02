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
        Section {
            // Someone who finished onboarding on a build without Screen Time never granted it.
            if screenTimeStatus != .approved {
                Button("Allow Screen Time access") {
                    Task {
                        try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                        screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
                    }
                }
            }
            AppPickerRow(platform: platform)
            // Locking does nothing until the app itself is picked, so don't show it as on.
            Toggle("Lock the \(platform.displayName) app", isOn: Binding(
                get: { locked },
                set: { model.setLocked($0, for: platform) }))
                .disabled(!hasApp)
            if locked {
                NavigationLink {
                    UnlockWindowsView(platform: platform)
                } label: {
                    LabeledContent("Unlock times", value: unlockTimesSummary)
                }
                PostModeControls(platform: platform)
            }
        } header: {
            Text("\(platform.displayName) app")
        } footer: {
            if screenTimeStatus != .approved {
                Text("Social Rewind needs Screen Time access to lock apps. Everything stays on your phone.")
            } else if !hasApp {
                Text("Select the \(platform.displayName) app first. Until then it isn't locked, and you can still open it as usual.")
            } else if locked {
                Text("Locked all day, except at its unlock times and in post mode.")
            }
        }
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
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button(model.selections[platform] == nil ? "Select \(platform.displayName)" : "Change selection") {
                draft = model.selections[platform] ?? FamilyActivitySelection()
                showPicker = true
            }
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
        }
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
        Toggle(isOn: binding(\.enabled)) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Post mode")
                Text("Open the real app for a while, from Home or the lock screen.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        if settings.enabled {
            Picker("Session length", selection: binding(\.minutes)) {
                ForEach(PostModeSettings.durations, id: \.self) { Text("\($0) min").tag($0) }
            }
            Picker("Daily allowance", selection: binding(\.dailyAllowanceMinutes)) {
                ForEach(PostModeSettings.dailyAllowances, id: \.self) { minutes in
                    Text(minutes == 0 ? "Off" : "\(minutes) min").tag(minutes)
                }
            }
            // The real time, not the tick's (see PlatformCard).
            TimelineView(.everyMinute) { _ in
                let used = Int(model.postModeUsedToday(platform, at: .now) / 60)
                LabeledContent("Post mode used today",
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
