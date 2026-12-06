import RewindCore
import SwiftUI
import WebKit

/// Full-screen filtered browser for one platform.
struct PlatformBrowserView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// Outlives this view, so closing and reopening keeps the page (see `BrowserSession`).
    let session: BrowserSession
    @State private var webView: WKWebView?
    @State private var prepared = false
    @State private var showSignInHelp = false
    /// Daily limit and focus schedules. Checked on open and every few seconds while open.
    @State private var access: BrowserAccess = .open(remaining: nil)
    @State private var showLimitWarning = false
    @State private var warnedAboutLimit = false

    /// How often the time in the browser is saved and the limit checked.
    private static let usageTick: Duration = .seconds(15)

    private var platform: Platform { session.platform }
    private var browser: BrowserController { session.controller }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
        }
        .onAppear {
            browser.reminderSettings = model.reminders
            browser.routeGuard = model.routeGuard(for: platform)
            browser.onEvent = { [model, platform] event in model.handle(event, from: platform) }
            browser.onLeaveTransientMode = { [model, platform, browser] url in
                // e.g. Following picked from Instagram's menu in the Stories view: load it with the saved settings.
                Self.switchTransientMode(to: nil, model: model, platform: platform, browser: browser, load: url)
            }
            model.browserDidOpen(platform)
            access = model.browserAccess(platform)
            if access.isOpen { open() } else { prepared = true }
        }
        .onDisappear {
            model.browserDidClose(platform)
            session.didClose()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.usageTick)
                if !Task.isCancelled { checkUsage() }
            }
        }
        .onChange(of: model.settings(for: platform)) { old, new in
            // grayscale and postCounter are CSS/DOM-only and update live in the isolated world.
            // Anything else (mode, features → routes/network) needs a reload so the page-world
            // bundle gets the new closure config.
            var liveOnly = old
            liveOnly.grayscale = new.grayscale
            liveOnly.postCounter = new.postCounter
            reapply(reload: liveOnly != new)
        }
        .onChange(of: model.developer) { _, _ in
            // Debug overlay and experimental network filtering are baked into the config: reload.
            reapply(reload: true)
        }
        .onChange(of: model.username(for: platform)) { _, _ in
            // A newly learned or edited username resolves templated homes ("/{username}/saved/").
            reapply(reload: true)
        }
        .onChange(of: model.reminders) { _, new in browser.reminderSettings = new }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { browser.minuteElapsed() }
            }
        }
        .sheet(isPresented: $showSignInHelp) {
            SignInHelpSheet(platform: platform)
        }
        .sheet(item: Bindable(browser).reminder) { reminder in
            ReminderSheet(reminder: reminder, platform: platform) { dismiss() }
                .presentationDetents([.medium])
        }
    }

    private func open() {
        defer { prepared = true }
        // nil → fail closed: no engine or rules, no page.
        guard let scripts = model.injectedScripts(for: platform), let pack = model.rulePack(for: platform) else { return }
        // A page that failed to load (offline, or the engine never reported ready) starts over,
        // as it did when every open made a new web view.
        if case .failed = browser.filterState { session.tearDown() }
        if session.webView == nil {
            let start = platform.startURL(startPath: model.routeGuard(for: platform)?.startPath ?? pack.pack.startPath)
            webView = session.webView(startURL: start, scripts: scripts)
        } else {
            webView = session.webView
            // Settings, the username or the rules changed while the browser was closed.
            if browser.installedScripts != scripts { browser.apply(scripts, liveUpdate: nil, reload: true) }
        }
        session.didOpen()
    }

    /// Saves the time so far and applies the daily limit: a minute's warning, then the limit screen.
    private func checkUsage() {
        model.recordUsage(platform)
        let new = model.browserAccess(platform)
        switch (access.isOpen, new.isOpen) {
        case (true, false): session.suspendMedia(true)
        case (false, true):
            if webView == nil { open() } else { session.suspendMedia(false) }
        default: break
        }
        if case .open(let remaining?) = new, remaining <= 60, !warnedAboutLimit {
            warnedAboutLimit = true
            withAnimation { showLimitWarning = true }
        }
        access = new
    }

    private func reapply(reload: Bool) {
        browser.routeGuard = model.routeGuard(for: platform)
        guard let scripts = model.injectedScripts(for: platform) else { return }
        browser.apply(scripts, liveUpdate: reload ? nil : model.liveUpdateScript(for: platform), reload: reload)
    }

    @ViewBuilder private var content: some View {
        if case .focus(let name, let until) = access {
            BrowserBlockedView(title: "\(name) until \(LockCopy.moment(until))",
                               systemImage: "moon.zzz",
                               message: "\(platform.displayName) opens again when \(name) ends.",
                               close: { dismiss() },
                               takeBreak: model.canRequestFocusBreak ? { model.requestFocusBreak(reopening: platform) } : nil)
        } else if case .limitReached(let until) = access {
            BrowserBlockedView(title: "Daily limit reached",
                               systemImage: "hourglass",
                               message: "You've used today's \(model.screenTime(for: platform).dailyLimitMinutes) minutes of \(platform.displayName). It opens again \(LockCopy.moment(until)).",
                               close: { dismiss() })
        } else if let webView {
            ZStack {
                WebViewContainer(webView: webView)
                // Fail closed: cover the page until the engine reports ready.
                if browser.filterState != .ready {
                    FilterStatusCover(state: browser.filterState, retry: browser.retry, close: { dismiss() })
                }
            }
            .overlay(alignment: .bottom) { blockedNotice }
            .overlay(alignment: .top) { limitWarning }
        } else if !prepared {
            Color(.systemBackground)
        } else {
            ContentUnavailableView("Filters unavailable",
                                   systemImage: "exclamationmark.shield",
                                   description: Text("This build is missing its filter engine or rules, so \(platform.displayName) can't be opened safely."))
        }
    }

    /// Enters or leaves a transient mode such as Instagram's Stories view (the main feed's stories
    /// row, which the Following feed doesn't have). It never loosens filters: posts stay hidden.
    @ViewBuilder private var transientModeButton: some View {
        let modes = model.rulePack(for: platform)?.pack.modes
        if let active = model.transientMode(for: platform) {
            Button("Feed") { switchTransientMode(to: nil) }
                .font(.subheadline)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Leave \(modes?[active]?.title ?? "this view")")
        } else if let id = model.offeredTransientModes(for: platform).first, let title = modes?[id]?.title {
            Button(title) { switchTransientMode(to: id) }
                .font(.subheadline)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }

    /// Loads the new mode's start page (a reload would keep the current page, e.g. the Following
    /// feed, which has no stories row).
    private func switchTransientMode(to id: String?) {
        Self.switchTransientMode(to: id, model: model, platform: platform, browser: browser, load: nil)
    }

    /// `load` nil → the new mode's start page.
    private static func switchTransientMode(to id: String?, model: AppModel, platform: Platform,
                                            browser: BrowserController, load: URL?) {
        model.setTransientMode(id, for: platform)
        browser.routeGuard = model.routeGuard(for: platform)
        guard let scripts = model.injectedScripts(for: platform), let guardrail = browser.routeGuard else { return }
        browser.apply(scripts, liveUpdate: nil, reload: true,
                      load: load ?? platform.startURL(startPath: guardrail.startPath))
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.body.weight(.semibold))
            }
            .accessibilityLabel("Close \(platform.displayName)")

            Text(platform.displayName).font(.headline)

            // Offered on sign-in and verification pages, and until the account is known at all
            // (a logged-out Instagram shows its login form on the home page).
            if browser.onSignInPage || model.username(for: platform) == nil {
                Button("Sign-in help") { showSignInHelp = true }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            Spacer()

            transientModeButton

            if model.settings(for: platform).postCounter {
                Text("\(browser.sessionPosts) \(browser.sessionPosts == 1 ? "post" : "posts")")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel("\(browser.sessionPosts) posts viewed this session")
            }
            // No settings button here on purpose: filters change from Home, outside the feed,
            // so they can't be loosened on impulse mid-scroll.
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder private var limitWarning: some View {
        if showLimitWarning {
            Text("1 minute left today")
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.top, 12)
                .transition(.opacity)
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation { showLimitWarning = false }
                }
        }
    }

    @ViewBuilder private var blockedNotice: some View {
        if browser.lastBlockedPath != nil {
            Text("Blocked by your settings")
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 24)
                .transition(.opacity)
                .task {
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation { browser.clearBlockedNotice() }
                }
        }
    }
}

/// Shown instead of the page when the browser can't be used right now (daily limit, focus).
struct BrowserBlockedView: View {
    let title: String
    let systemImage: String
    let message: String
    let close: () -> Void
    /// During a focus session with a PIN set: ask for it and take a break.
    var takeBreak: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)
            Text(title).font(AppFont.title(28)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
            Text(message).font(AppFont.body).foregroundStyle(Palette.secondary).multilineTextAlignment(.center)
            Spacer()
            Button("Close", action: close).buttonStyle(PrimaryButtonStyle())
            if let takeBreak {
                Button("Take a break · needs PIN", action: takeBreak).buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
    }
}

struct FilterStatusCover: View {
    let state: BrowserController.FilterState
    let retry: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            switch state {
            case .loading:
                ProgressView("Applying your filters…")
            case .failed(let reason):
                ContentUnavailableView {
                    Label("Filters didn't load", systemImage: "exclamationmark.shield")
                } description: {
                    Text(reason)
                } actions: {
                    HStack {
                        Button("Close", action: close).buttonStyle(.bordered)
                        Button("Retry", action: retry).buttonStyle(.borderedProminent)
                    }
                }
            case .ready:
                EmptyView()
            }
        }
    }
}

struct ReminderSheet: View {
    @Environment(\.dismiss) private var dismissSheet
    let reminder: BrowserController.Reminder
    let platform: Platform
    let closePlatform: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text(headline)
                .font(AppFont.title(24))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            Text("Is this still how you want to spend your time?")
                .font(AppFont.body)
                .foregroundStyle(Palette.secondary)
            VStack(spacing: 10) {
                Button("Close \(platform.displayName)") {
                    dismissSheet()
                    closePlatform()
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Keep going") { dismissSheet() }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.ink))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
    }

    private var headline: String {
        let posts = "\(reminder.posts) \(reminder.posts == 1 ? "post" : "posts")"
        let minutes = "\(reminder.minutes) \(reminder.minutes == 1 ? "minute" : "minutes")"
        switch (reminder.posts > 0, reminder.minutes > 0) {
        case (true, true): return "You've seen \(posts) in \(minutes)."
        case (true, false): return "You've seen \(posts)."
        case (false, _): return "You've been here \(minutes)."
        }
    }
}
