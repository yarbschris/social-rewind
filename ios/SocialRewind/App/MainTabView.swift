import RewindCore
import SwiftUI

/// The app's tabs, in order. Swiping moves through them in this order too, so reordering the
/// cases reorders both.
enum AppTab: String, CaseIterable, Hashable {
    case home, stats, sleep, settings

    var title: String {
        switch self {
        case .home: "Home"
        case .stats: "Stats"
        case .sleep: "Sleep"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .stats: "chart.bar"
        case .sleep: "moon.zzz"
        case .settings: "gearshape"
        }
    }

    /// The neighbour in `allCases`, or nil at either end.
    func neighbour(_ step: Int) -> AppTab? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return nil }
        let next = index + step
        return all.indices.contains(next) ? all[next] : nil
    }
}

/// Home | Stats | Sleep | Settings. Tap the bar or swipe across a tab's main screen.
struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { item in
                content(for: item)
                    .tabItem { Label(item.title, systemImage: item.systemImage) }
                    .tag(item)
            }
        }
        // The browser and the post-mode countdown cover every tab, so the shield and deep links
        // can open them whichever tab is showing.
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

    @ViewBuilder private func content(for item: AppTab) -> some View {
        switch item {
        case .home:
            HomeView(tab: $tab)
        case .stats:
            NavigationStack { StatsView().swipesBetweenTabs($tab) }
        case .sleep:
            NavigationStack { SleepModeView().swipesBetweenTabs($tab) }
        case .settings:
            NavigationStack { GlobalSettingsView().swipesBetweenTabs($tab) }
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

extension View {
    /// A clearly horizontal swipe moves to the next or previous tab. Put it on a tab's root screen
    /// only, so pushed screens keep the system's swipe-back gesture.
    func swipesBetweenTabs(_ tab: Binding<AppTab>) -> some View {
        simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 80, abs(dx) > abs(dy) * 2,
                      let next = tab.wrappedValue.neighbour(dx < 0 ? 1 : -1) else { return }
                // No SwiftUI animation: the tab bar animates its own highlight, as on a tap. Wrapping
                // this in withAnimation pushed that highlight past the bar's edge in one direction.
                tab.wrappedValue = next
            }
        )
    }
}

/// Settings that apply to every platform. For now, the settings PIN.
struct GlobalSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                NavigationLink { SettingsPinView() } label: {
                    LabeledContent("Settings PIN", value: model.settingsPin == nil ? "Off" : "On")
                }
            } footer: {
                Text("Each platform's own settings are on Home.")
            }
        }
        .navigationTitle("Settings")
    }
}
