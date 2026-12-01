import RewindCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    /// Platforms pushed onto the stack show their settings (Settings, or Post mode while it's off).
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if model.hasActiveLocks && model.notificationsAllowed == false {
                    NotificationsOffSection()
                }

                ForEach(Platform.allCases.filter(\.isAvailable)) { platform in
                    PlatformCard(platform: platform) { path.append(platform) }
                }

                Section {
                    NavigationLink { SleepModeView() } label: {
                        LabeledContent("Sleep mode", value: model.sleep.enabled ? LockCopy.range(model.sleep.window) : "Off")
                    }
                    NavigationLink { SettingsPinView() } label: {
                        LabeledContent("Settings PIN", value: model.settingsPin == nil ? "Off" : "On")
                    }
                }

                Section {
                    EmptyView()
                } footer: {
                    let later = Platform.allCases.filter { !$0.isAvailable }.map(\.displayName)
                    if !later.isEmpty {
                        Text("Coming later: \(later.formatted(.list(type: .and))).")
                    }
                }
            }
            .navigationTitle("Social Rewind")
            .navigationDestination(for: Platform.self) { platform in
                PlatformSettingsView(platform: platform)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { StatsView() } label: { Image(systemName: "chart.bar") }
                        .accessibilityLabel("Today's stats")
                }
            }
            .fullScreenCover(item: fullScreen) { item in
                switch item {
                case .browser(let platform):
                    PlatformBrowserView(session: model.browserSessions.session(for: platform))
                        .environment(model)
                case .postMode(let platform):
                    PostModeCountdownView(platform: platform)
                        .environment(model)
                }
            }
        }
    }
}

/// What covers Home. One cover with two kinds, so switching from the browser to a post-mode
/// countdown replaces it instead of presenting a second cover on top.
private enum FullScreen: Identifiable, Hashable {
    case browser(Platform)
    case postMode(Platform)

    var id: String {
        switch self {
        case .browser(let p): "browser.\(p.rawValue)"
        case .postMode(let p): "postMode.\(p.rawValue)"
        }
    }
}

extension HomeView {
    private var fullScreen: Binding<FullScreen?> {
        Binding(
            get: { model.postModeCountdown.map(FullScreen.postMode) ?? model.openPlatform.map(FullScreen.browser) },
            set: { item in
                if item == nil {
                    model.postModeCountdown = nil
                    model.openPlatform = nil
                }
            }
        )
    }
}

/// One platform: its name and state, then Open, Settings and Post mode.
private struct PlatformCard: View {
    @Environment(AppModel.self) private var model
    let platform: Platform
    let showSettings: () -> Void

    var body: some View {
        Section {
            TimelineView(.everyMinute) { context in
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(platform.displayName).font(.title3.weight(.semibold))
                        // An empty Text still takes a line.
                        let summary = summary(at: context.date)
                        if !summary.isEmpty {
                            Text(summary).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if let session = model.activePostMode(platform, at: context.date) {
                        PostModeProgress(session: session, now: context.date)
                    }
                    // Plain buttons in one row: a NavigationLink would make the whole row one tap target.
                    HStack(spacing: 8) {
                        Button { model.openPlatform = platform } label: {
                            Text("Open").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.rulePack(for: platform) == nil)

                        Button(action: showSettings) {
                            Text("Settings").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        if BuildFeatures.screenTime {
                            postModeButton(now: context.date)
                                .buttonStyle(.bordered)
                        }
                    }
                    .controlSize(.regular)
                }
                .padding(.vertical, 6)
            }
        }
    }

    /// Starts post mode; ends a running session; or, while post mode is off or the app isn't
    /// locked, opens the settings where it's turned on.
    @ViewBuilder private func postModeButton(now: Date) -> some View {
        if model.activePostMode(platform, at: now) != nil {
            Button(role: .destructive) { model.endPostMode(platform) } label: {
                Text("Lock now").frame(maxWidth: .infinity)
            }
            .accessibilityHint("Ends post mode and locks the \(platform.displayName) app again.")
        } else if model.canStartPostMode(platform, at: now) {
            Button { model.requestPostMode(platform) } label: {
                Text("Post mode").frame(maxWidth: .infinity)
            }
            .accessibilityHint("Opens the real \(platform.displayName) app for \(model.screenTime(for: platform).postMode.minutes) minutes, after a countdown.")
        } else if model.lockPolicy.sleepInterval(at: now) != nil {
            Button {} label: { Text("Post mode").frame(maxWidth: .infinity) }
                .disabled(true)
                .accessibilityHint("Not during sleep mode.")
        } else {
            Button(action: showSettings) {
                Text("Post mode").frame(maxWidth: .infinity)
            }
            .accessibilityHint("Post mode is off. Opens settings to turn it on.")
        }
    }

    /// Lock state (when this build has Screen Time), then the mode, or in normal mode how many filters are on.
    private func summary(at now: Date) -> String {
        let lockState: String? = if let status = model.lockStatus(for: platform, at: now) {
            if case .temporary(.postMode) = status.reason {
                nil // PostModeProgress says it
            } else {
                LockCopy.summary(status, now: now)
            }
        } else {
            BuildFeatures.screenTime ? "App not locked" : nil
        }
        return [lockState, modeSummary].compactMap { $0 }.joined(separator: " · ")
    }

    private var modeSummary: String? {
        guard let pack = model.rulePack(for: platform)?.pack else { return nil }
        let settings = model.settings(for: platform)
        if let title = pack.modes?[settings.mode]?.title { return title }
        let available = pack.features.values.filter(\.isAvailable).count
        let on = settings.effectiveFeatures(for: pack).values.filter { $0 }.count
        return available > 0 ? "\(on) of \(available) filters on" : nil
    }
}

/// How much of a running post-mode session's limit is used, and when the app locks again.
private struct PostModeProgress: View {
    let session: TemporaryUnlock
    let now: Date

    var body: some View {
        let total = max(session.end.timeIntervalSince(session.start), 1)
        let used = min(max(now.timeIntervalSince(session.start), 0), total)
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: used, total: total)
            Text("Post mode · \(Int(used / 60)) of \(Int((total / 60).rounded())) min used · locks \(LockCopy.moment(session.end, now: now))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Without notifications, the shield's "Open in Social Rewind" button does nothing visible.
private struct NotificationsOffSection: View {
    var body: some View {
        Section {
            Label("Notifications are off", systemImage: "bell.slash")
                .font(.headline)
            Text("When you open a locked app, Social Rewind reaches you with a notification. Apple doesn't let the lock screen open apps directly. Without notifications, the lock screen's button can't bring you here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Turn on in Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        }
    }
}
