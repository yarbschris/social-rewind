import RewindCore
import SwiftUI

/// The app's tabs, in order. The pager and the tab bar both follow this order, so reordering the
/// cases reorders both.
enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case home, stats, focus, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .stats: "Stats"
        case .focus: "Focus"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .stats: "chart.bar"
        case .focus: "moon"
        case .settings: "lock"
        }
    }
}

/// Screens pushed over the tabs. They cover the pager and the tab bar, so the system's swipe-back
/// never competes with the pager's swipe.
enum Route: Hashable {
    case platformSettings(Platform)
    /// A focus schedule's editor; nil adds a new one.
    case focusSchedule(UUID?)
}

/// Pushes a `Route` from anywhere under `MainTabView`.
struct NavigateAction {
    let action: (Route) -> Void
    func callAsFunction(_ route: Route) { action(route) }
}

private struct NavigateKey: EnvironmentKey {
    // Computed: a stored static of a non-Sendable type isn't allowed under Swift 6.
    static var defaultValue: NavigateAction { NavigateAction { _ in } }
}

extension EnvironmentValues {
    var navigate: NavigateAction {
        get { self[NavigateKey.self] }
        set { self[NavigateKey.self] = newValue }
    }
}

/// Home | Stats | Focus | Settings: a paging TabView, so tabs swipe, under a custom tab bar.
struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: AppTab = .home
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $tab) {
                ForEach(AppTab.allCases) { item in
                    page(item).tag(item)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Palette.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { AppTabBar(selection: $tab) }
            .toolbar(.hidden, for: .navigationBar)
            // The back button on pushed screens says where it goes.
            .navigationTitle(tab.title)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .platformSettings(let platform): PlatformSettingsView(platform: platform)
                case .focusSchedule(let id): FocusScheduleEditor(id: id)
                }
            }
        }
        .environment(\.navigate, NavigateAction { path.append($0) })
        // The browser and the post-mode countdown cover everything, so the shield and deep links
        // open them whichever tab is showing, and in-browser gestures never reach the pager.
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

    @ViewBuilder private func page(_ item: AppTab) -> some View {
        switch item {
        case .home: HomeView()
        case .stats: StatsView()
        case .focus: FocusView()
        case .settings: GlobalSettingsView()
        }
    }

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

/// What covers the tabs. One cover with two kinds, so switching from the browser to a post-mode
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

/// White bar, accent icon and label for the selected tab, and a short indicator along the top edge
/// that slides between tabs.
private struct AppTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        let tabs = AppTab.allCases
        HStack(spacing: 0) {
            ForEach(tabs) { item in
                let selected = item == selection
                Button {
                    withAnimation(.snappy(duration: 0.32)) { selection = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 20, weight: .semibold))
                            .frame(height: 24)
                        Text(item.title).font(AppFont.text(11, .semibold, relativeTo: .caption2))
                    }
                    .foregroundStyle(selected ? Color.accentColor : Palette.tabInactive)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .overlay(alignment: .topLeading) {
            GeometryReader { geo in
                let slot = (geo.size.width - 16) / CGFloat(tabs.count)
                let index = CGFloat(tabs.firstIndex(of: selection) ?? 0)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: slot * 0.3, height: 3)
                    .offset(x: 8 + slot * index + slot * 0.35)
                    .animation(.snappy(duration: 0.32), value: selection)
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .top) { Rectangle().fill(Palette.barBorder).frame(height: 1) }
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
    }
}

/// Settings that apply to every platform: protection and filter rules.
struct GlobalSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 18) {
            ScreenTitle(title: "Settings")

            SectionCard(title: "Protection",
                        footer: "Notifications tell you when post mode is about to end, and are the lock screen's fallback way to send you here.") {
                NavigationRow(title: "Settings PIN", value: model.settingsPin == nil ? "Off" : "On") { SettingsPinView() }
                RowDivider()
                ActionRow(title: "Notifications",
                          value: notificationsValue,
                          valueColor: model.notificationsAllowed == true ? Palette.success : Palette.secondary) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                }
            }

            SectionCard(title: "Filter rules",
                        footer: "When this is on, Social Rewind downloads updated filter rules from its public GitHub repository. Nothing about you is sent. Off by default.") {
                ToggleRow(title: "Update automatically", isOn: $model.developer.autoUpdateRules)
                if model.developer.autoUpdateRules {
                    RowDivider()
                    ActionRow(title: "Check now") { Task { await model.refreshRulesIfNeeded(force: true) } }
                    if let status = model.ruleRefreshStatus {
                        Text(status).font(AppFont.caption).foregroundStyle(Palette.secondary).padding(.bottom, 12)
                    }
                }
                ForEach(Platform.allCases.filter(\.isAvailable)) { platform in
                    if let revision = model.rulePack(for: platform)?.pack.revision {
                        RowDivider()
                        ValueRow(title: "\(platform.displayName) rules", value: "r\(revision)")
                    }
                }
            }

            #if DEBUG
            SectionCard(title: "Developer") {
                ToggleRow(title: "Show filter debug overlay", isOn: $model.developer.debugOverlay)
                RowDivider()
                ToggleRow(title: "Experimental network filtering", isOn: $model.developer.experimentalNetworkFiltering)
            }
            #endif

            Text("No accounts, no servers, no tracking. Everything stays on this iPhone.")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
        }
        .screenScroll(spacing: 18)
    }

    private var notificationsValue: String {
        switch model.notificationsAllowed {
        case true?: "On"
        case false?: "Off"
        case nil: "…"
        }
    }
}
