import RewindCore
import SwiftUI

/// Home: today's count, a card per platform, and the platforms coming later.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ScreenTitle(title: "Social Rewind", subtitle: "The parts of social media you want, nothing else.")

            if model.hasActiveLocks && model.notificationsAllowed == false {
                NotificationsOffCard()
            }

            TodayCard(summary: StatsSummary(stats: model.stats, range: .week))

            ForEach(Platform.allCases.filter(\.isAvailable)) { platform in
                PlatformCard(platform: platform)
            }

            ComingLater()
        }
        .screenScroll()
    }
}

/// Dark card: posts seen today against the last week's average, with a 7-day sparkline.
private struct TodayCard: View {
    let summary: StatsSummary

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Posts seen today").font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                Text("\(summary.today)")
                    .font(AppFont.number(40))
                    .foregroundStyle(Palette.Hero.text)
                    .contentTransition(.numericText())
                Text(comparison.text).font(AppFont.caption).foregroundStyle(comparison.color)
            }
            Spacer(minLength: 12)
            Sparkline(days: Array(summary.days.suffix(7)))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.Hero.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Posts seen today: \(summary.today). \(comparison.text).")
    }

    private var comparison: (text: String, color: Color) {
        guard let difference = summary.todayVersusAverage else {
            return ("Your usual shows after your first full day", Palette.Hero.tertiary)
        }
        switch difference {
        case ..<0: return ("\(-difference) fewer than usual", Palette.Hero.good)
        case 0: return ("Same as usual", Palette.Hero.secondary)
        default: return ("\(difference) more than usual", Palette.Hero.over)
        }
    }
}

/// Seven small bars, today in the accent colour.
private struct Sparkline: View {
    let days: [StatsSummary.Day]

    var body: some View {
        let top = max(days.map(\.count).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(index == days.count - 1 ? Color.accentColor : Palette.Hero.bar)
                    .frame(width: 8, height: max(4, 44 * CGFloat(day.count) / CGFloat(top)))
            }
        }
        .frame(height: 44, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// One platform: name and filters, lock state, active filters, Open, and post mode.
private struct PlatformCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.navigate) private var navigate
    let platform: Platform

    var body: some View {
        Card {
            header
            // Redraws every few seconds so a session's bar moves smoothly. State is judged by the
            // real time, not the tick's: a change between ticks (a session just started) must show
            // at once, and the tick's date would still be before it.
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                let now = Date.now
                let focus = model.lockPolicy.focusSession(at: now)
                let pause = model.lockPolicy.activeBreak(at: now)
                VStack(alignment: .leading, spacing: 12) {
                    if let focus {
                        FocusNotice(session: focus, pause: pause, now: now)
                    } else if let pill = lockPill(at: now) {
                        StatusPill(text: pill.text, systemImage: pill.icon, kind: pill.kind)
                    }
                    if let session = model.activePostMode(platform, at: now) {
                        PostModeProgress(session: session, now: now)
                    }
                    chips
                    Button("Open \(platform.displayName)") { model.openPlatform = platform }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(model.rulePack(for: platform) == nil || (focus != nil && pause == nil))
                    if let focus {
                        focusButtons(focus, pause: pause)
                    } else if BuildFeatures.screenTime {
                        postModeButton(now: now)
                        if let allowance = allowanceText(at: now) {
                            Text(allowance).font(AppFont.caption).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            // A neutral symbol, not the platform's logo (CLAUDE.md: no platform trademarks).
            Image(systemName: "camera")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, height: 44)
                .background(Palette.iconTile, in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(platform.displayName).font(AppFont.text(18, .semibold, relativeTo: .headline)).foregroundStyle(Palette.ink)
                if let summary = filterSummary {
                    Text(summary).font(AppFont.caption).foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 8)
            Button { navigate(.platformSettings(platform)) } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(platform.displayName) settings")
        }
    }

    // MARK: Filters

    /// The mode, or in normal mode how many filters are on.
    private var filterSummary: String? {
        guard let pack = model.rulePack(for: platform)?.pack else { return nil }
        let settings = model.settings(for: platform)
        if let title = pack.modes?[settings.effectiveMode(for: pack)]?.title { return title }
        let available = pack.features.values.filter(\.isAvailable).count
        let on = settings.effectiveFeatures(for: pack).values.filter { $0 }.count
        return available > 0 ? "\(on) of \(available) filters on" : nil
    }

    /// Up to three active filters (the mode first), then "+N more". The rule pack's own titles.
    @ViewBuilder private var chips: some View {
        let titles = activeFilterTitles
        if !titles.isEmpty {
            FlowLayout(spacing: 6) {
                ForEach(titles.prefix(3), id: \.self) { Chip(text: $0) }
                if titles.count > 3 { Chip(text: "+\(titles.count - 3) more") }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var activeFilterTitles: [String] {
        guard let loaded = model.rulePack(for: platform) else { return [] }
        let settings = model.settings(for: platform)
        let effective = settings.effectiveFeatures(for: loaded.pack)
        var titles: [String] = []
        if let mode = loaded.pack.modes?[settings.effectiveMode(for: loaded.pack)] { titles.append(mode.title) }
        for group in RulePack.FeatureGroup.allCases {
            titles += loaded.features(in: group).filter { effective[$0.id] == true }.map(\.def.title)
        }
        return titles
    }

    // MARK: Lock state

    private func lockPill(at now: Date) -> (text: String, icon: String, kind: StatusPill.Kind)? {
        guard BuildFeatures.screenTime else { return nil }
        guard let status = model.lockStatus(for: platform, at: now) else {
            return ("App not locked. Set it up in settings.", "lock.open", .neutral)
        }
        switch status.reason {
        case .locked:
            if let until = status.until {
                return ("App locked until \(LockCopy.moment(until, now: now)). Open it here instead.", "lock.fill", .success)
            }
            return ("App locked. Open it here instead.", "lock.fill", .success)
        case .focus:
            return nil // FocusNotice says it
        case .unlockWindow:
            return (LockCopy.summary(status, now: now), "lock.open", .warning)
        case .temporary(.signIn):
            return ("App unlocked to approve a sign-in", "lock.open", .warning)
        case .temporary(.postMode):
            return nil // PostModeProgress says it
        case .lockOff:
            return ("App not locked", "lock.open", .neutral)
        }
    }

    // MARK: Focus

    /// During a focus session: take a break (or end one), and why post mode isn't offered.
    @ViewBuilder private func focusButtons(_ session: FocusSettings.Session, pause: FocusBreak?) -> some View {
        if pause != nil {
            Button("End break now") { model.endFocusBreak() }
                .buttonStyle(SecondaryButtonStyle(tint: .red))
                .accessibilityHint("Locks everything again until \(LockCopy.moment(session.end)).")
            Text(BuildFeatures.screenTime ? "The \(platform.displayName) app and post mode stay locked." : "")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
        } else if model.settingsPin != nil {
            Button("Take a break · needs PIN") { model.requestFocusBreak() }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityHint("Opens \(platform.displayName) here for \(FocusSettings.breakMinutes) minutes.")
            if BuildFeatures.screenTime {
                Text("Post mode isn't available during \(session.name).")
                    .font(AppFont.caption).foregroundStyle(Palette.secondary)
            }
        } else {
            Text("Breaks from \(session.name) need a settings PIN. Set one in Settings.")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
        }
    }

    // MARK: Post mode

    /// Starts post mode; ends a running session; or, while post mode is off or the app isn't
    /// locked, opens the settings where it's turned on.
    @ViewBuilder private func postModeButton(now: Date) -> some View {
        if model.activePostMode(platform, at: now) != nil {
            Button("Lock now") { model.endPostMode(platform) }
                .buttonStyle(SecondaryButtonStyle(tint: .red))
                .accessibilityHint("Ends post mode and locks the \(platform.displayName) app again.")
        } else if let minutes = model.postModeSessionMinutes(platform, at: now) {
            Button("Post mode · \(minutes) min") { model.requestPostMode(platform) }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityHint("Opens the real \(platform.displayName) app for \(minutes) minutes, after a countdown.")
        } else if let remaining = model.postModeRemaining(platform, at: now), remaining < 60,
                  model.screenTime(for: platform).postMode.enabled {
            Button("Post mode") {}
                .buttonStyle(SecondaryButtonStyle())
                .disabled(true)
                .accessibilityHint("Today's post mode allowance is used up.")
        } else {
            Button("Set up post mode") { navigate(.platformSettings(platform)) }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.secondary))
                .accessibilityHint("Post mode is off. Opens settings to turn it on.")
        }
    }

    /// "Post mode today: 12 of 30 min", when post mode is on with a daily allowance.
    private func allowanceText(at now: Date) -> String? {
        let settings = model.screenTime(for: platform).postMode
        guard settings.enabled, settings.dailyAllowanceMinutes > 0,
              model.lockedPlatforms.contains(platform), model.hasApp(platform) else { return nil }
        let used = min(Int(model.postModeUsedToday(platform, at: now) / 60), settings.dailyAllowanceMinutes)
        let usedUp = (model.postModeRemaining(platform, at: now) ?? 60) < 60
        return usedUp
            ? "Post mode used up for today (\(settings.dailyAllowanceMinutes) min)"
            : "Post mode today: \(used) of \(settings.dailyAllowanceMinutes) min"
    }
}

/// How much of a running post-mode session's limit is used, and when the app locks again.
private struct PostModeProgress: View {
    let session: TemporaryUnlock
    let now: Date

    var body: some View {
        let total = max(session.end.timeIntervalSince(session.start), 1)
        let used = min(max(now.timeIntervalSince(session.start), 0), total)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Post mode", systemImage: "lock.open").font(AppFont.text(13, .semibold, relativeTo: .footnote))
                Spacer()
                Text("locks \(LockCopy.moment(session.end, now: now))").font(AppFont.caption)
            }
            .foregroundStyle(Palette.warning)
            ProgressView(value: used, total: total).tint(.accentColor)
            Text("\(Int(used / 60)) of \(Int((total / 60).rounded())) min used")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
        }
        .padding(12)
        .background(Palette.warningBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Outlined capsules for the platforms that aren't available yet.
private struct ComingLater: View {
    var body: some View {
        let later = Platform.allCases.filter { !$0.isAvailable }.map(\.displayName)
        if !later.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Coming later").font(AppFont.sectionLabel).foregroundStyle(Palette.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(later.prefix(4), id: \.self) { OutlineCapsule(text: $0) }
                    if later.count > 4 { OutlineCapsule(text: "+\(later.count - 4)") }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Coming later: \(later.formatted(.list(type: .and)))")
            }
        }
    }
}

/// Without notifications, post mode can't warn before it ends, and on iOS versions where the shield
/// can't open the app directly, its button has no way to reach Social Rewind.
private struct NotificationsOffCard: View {
    var body: some View {
        Card(spacing: 10) {
            Label("Notifications are off", systemImage: "bell.slash")
                .font(AppFont.bodySemibold)
                .foregroundStyle(Palette.ink)
            Text("Post mode can't warn you before it ends, and on some iOS versions the lock screen reaches Social Rewind through a notification.")
                .font(AppFont.caption)
                .foregroundStyle(Palette.secondary)
            Button("Turn on in Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}

/// "Work until 5:00 PM. Everything is locked.", or the break's countdown.
private struct FocusNotice: View {
    let session: FocusSettings.Session
    let pause: FocusBreak?
    let now: Date

    var body: some View {
        if let pause {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Break from \(session.name)").font(AppFont.text(14, .semibold))
                    Spacer()
                    Text("\(max(1, Int((pause.end.timeIntervalSince(now) / 60).rounded(.up)))) min left").font(AppFont.text(14))
                }
                BreakProgress(pause: pause, now: now, track: Palette.warning.opacity(0.2), fill: Palette.warning)
                Text("Locks again at \(LockCopy.moment(pause.end, now: now))").font(AppFont.caption)
            }
            .foregroundStyle(Palette.warning)
            .padding(12)
            .background(Palette.warningBackground, in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
            .accessibilityElement(children: .combine)
        } else {
            StatusPill(text: "\(LockCopy.focus(session.label, until: session.end, now: now)). Everything is locked.",
                       systemImage: session.schedules.first?.kind.symbol ?? "moon.fill", kind: .neutral)
        }
    }
}
