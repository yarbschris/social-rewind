import FamilyControls
import RewindCore
import SwiftUI

/// The Focus tab: every focus schedule, what's running now, and the PIN break.
struct FocusView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.navigate) private var navigate

    var body: some View {
        // Refreshes so "On now", the break countdown and the running card come and go on time.
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            content(now: .now)
        }
    }

    private func content(now: Date) -> some View {
        let policy = model.lockPolicy
        return VStack(alignment: .leading, spacing: 18) {
            ScreenTitle(title: "Focus", subtitle: "Lock everything on a schedule.")

            if let session = policy.focusSession(at: now) {
                RunningFocusCard(session: session, onBreak: policy.activeBreak(at: now), now: now)
            }

            Text("Schedules")
                .font(AppFont.sectionLabel)
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, 4)
                .padding(.bottom, -8)

            ForEach(model.focus.schedules) { schedule in
                FocusScheduleCard(schedule: schedule, now: now)
            }

            Button {
                navigate(.focusSchedule(nil))
            } label: {
                Label("Add schedule", systemImage: "plus")
                    .font(AppFont.text(15, .semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous)
                        .strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)

            explanation

            Text("Adding a schedule or making one longer is free. Turning one off, shortening it, deleting it or taking apps out of it needs your settings PIN.")
                .font(AppFont.caption).foregroundStyle(Palette.secondary).lineSpacing(3)
                .padding(.horizontal, 4)

            if let problem = model.scheduleProblem {
                Text(problem).font(AppFont.caption).foregroundStyle(.red)
            }
        }
        .screenScroll(spacing: 18)
    }

    private var platforms: String {
        Platform.allCases.filter(\.isAvailable).map(\.displayName).formatted(.list(type: .and))
    }

    private var effects: [String] {
        var list: [String] = []
        if BuildFeatures.screenTime {
            list.append("The \(platforms) app stays locked, even at its unlock times.")
            list.append("\(platforms) in Social Rewind closes, and post mode can't start.")
            list.append("Apps you add to the schedule are locked too.")
        } else {
            list.append("\(platforms) in Social Rewind closes.")
        }
        list.append("A break needs your settings PIN and lasts \(FocusSettings.breakMinutes) minutes.")
        return list
    }

    private var explanation: some View {
        Card(spacing: 12) {
            Text("While a schedule is on").font(AppFont.bodySemibold).foregroundStyle(Palette.ink)
            ForEach(effects, id: \.self) { effect in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.success)
                    Text(effect).font(AppFont.text(14)).foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension FocusSchedule.Kind {
    /// Work: a briefcase, Sleep: a moon, Custom: a clock.
    var symbol: String {
        switch self {
        case .work: "briefcase.fill"
        case .sleep: "moon.fill"
        case .custom: "clock.fill"
        }
    }
}

/// "3 apps, 1 category, 2 websites", or nil when nothing extra is picked.
func extraAppsSummary(_ selection: FamilyActivitySelection?) -> String? {
    guard let selection else { return nil }
    func count(_ n: Int, _ one: String, _ many: String) -> String? { n == 0 ? nil : "\(n) \(n == 1 ? one : many)" }
    let parts = [count(selection.applicationTokens.count, "app", "apps"),
                 count(selection.categoryTokens.count, "category", "categories"),
                 count(selection.webDomainTokens.count, "website", "websites")].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
}

/// Dark card while a session runs: until when, what's locked, and the break.
private struct RunningFocusCard: View {
    @Environment(AppModel.self) private var model
    let session: FocusSettings.Session
    let onBreak: FocusBreak?
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                pill
                Spacer()
                Text(session.label).font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                    .multilineTextAlignment(.trailing)
            }
            if let onBreak {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Locks again at").font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                    Text(LockCopy.moment(onBreak.end, now: now)).font(AppFont.number(44)).foregroundStyle(Palette.Hero.text)
                }
                BreakProgress(pause: onBreak, now: now)
                Text("\(Platform.instagram.displayName) in Social Rewind and the apps \(session.name) locks are open. The \(Platform.instagram.displayName) app and post mode stay locked.")
                    .font(AppFont.text(14)).foregroundStyle(Palette.Hero.secondary).fixedSize(horizontal: false, vertical: true)
                Button("End break now") { model.endFocusBreak() }
                    .buttonStyle(HeroButtonStyle())
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Locked until").font(AppFont.caption).foregroundStyle(Palette.Hero.secondary)
                    Text(LockCopy.moment(session.end, now: now)).font(AppFont.number(44)).foregroundStyle(Palette.Hero.text)
                        .minimumScaleFactor(0.6).lineLimit(1)
                }
                Text(lockedText).font(AppFont.text(14)).foregroundStyle(Palette.Hero.secondary).fixedSize(horizontal: false, vertical: true)
                if model.settingsPin == nil {
                    Text("Breaks need a settings PIN. Set one in Settings.")
                        .font(AppFont.caption).foregroundStyle(Palette.Hero.tertiary)
                } else {
                    Button("Take a break") { model.requestFocusBreak() }
                        .buttonStyle(HeroButtonStyle())
                        .accessibilityHint("Asks for your settings PIN, then opens things for \(FocusSettings.breakMinutes) minutes.")
                    Text("Needs your PIN · \(FocusSettings.breakMinutes) minutes, then it locks again")
                        .font(AppFont.text(12, relativeTo: .caption)).foregroundStyle(Palette.Hero.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.Hero.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }

    private var pill: some View {
        let breakOn = onBreak != nil
        return Label(breakOn ? "On a break" : "On now", systemImage: breakOn ? "cup.and.saucer.fill" : "circle.fill")
            .font(AppFont.text(13, .semibold, relativeTo: .footnote))
            .labelStyle(PillLabelStyle())
            .foregroundStyle(breakOn ? Palette.Hero.over : Palette.Hero.good)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(breakOn ? Palette.Hero.overBackground : Palette.Hero.goodBackground, in: Capsule())
    }

    private var lockedText: String {
        let platform = Platform.instagram.displayName
        let extras = session.schedules.compactMap { extraAppsSummary(model.focusSelections[$0.id]) }
        let base = "\(platform), and \(platform) in Social Rewind"
        return extras.isEmpty ? "\(base)." : "\(base), plus \(extras.joined(separator: "; "))."
    }
}

private struct PillLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8))
            configuration.title
        }
    }
}

/// White button on the dark card.
struct HeroButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.text(16, .semibold))
            .foregroundStyle(Palette.Hero.background)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.white.opacity(configuration.isPressed ? 0.85 : 1),
                        in: RoundedRectangle(cornerRadius: Metrics.buttonRadius, style: .continuous))
    }
}

/// How much of the break is used.
struct BreakProgress: View {
    let pause: FocusBreak
    let now: Date
    var track: Color = Palette.Hero.track
    var fill: Color = Palette.Hero.over

    var body: some View {
        let total = max(pause.end.timeIntervalSince(pause.start), 1)
        let used = min(max(now.timeIntervalSince(pause.start), 0), total)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(6, geo.size.width * used / total))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Break")
        .accessibilityValue("\(Int(((total - used) / 60).rounded(.up))) minutes left")
    }
}

/// One schedule: name, days and times, what else it locks, and its switch.
private struct FocusScheduleCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.navigate) private var navigate
    let schedule: FocusSchedule
    let now: Date

    var body: some View {
        let running = model.lockPolicy.focusSession(at: now)?.schedules.contains { $0.id == schedule.id } == true
        HStack(spacing: 14) {
            Button {
                navigate(.focusSchedule(schedule.id))
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: schedule.kind.symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 44, height: 44)
                        .background(Palette.iconTile, in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(schedule.name.isEmpty ? "Untitled" : schedule.name)
                                .font(AppFont.text(16, .semibold)).foregroundStyle(Palette.ink)
                            if running {
                                Text("On now")
                                    .font(AppFont.text(11, .semibold, relativeTo: .caption2))
                                    .foregroundStyle(Palette.success)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Palette.successBackground, in: Capsule())
                            }
                        }
                        Text("\(LockCopy.weekdays(schedule.window.weekdays)) · \(LockCopy.range(schedule.window))")
                            .font(AppFont.text(14)).foregroundStyle(Palette.ink)
                        Text(detail).font(AppFont.caption).foregroundStyle(Palette.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit this schedule")

            Toggle("", isOn: Binding(get: { schedule.enabled },
                                     set: { model.setFocusEnabled($0, for: schedule.id) }))
                .labelsHidden()
                .tint(.accentColor)
                .accessibilityLabel(schedule.name)
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
    }

    private var detail: String {
        guard schedule.enabled else { return "Off" }
        if let extra = extraAppsSummary(model.focusSelections[schedule.id]) { return "Also locks \(extra)" }
        if let next = schedule.window.nextStart(after: now, calendar: .current) { return "Starts \(LockCopy.moment(next, now: now))" }
        return "Locks Instagram"
    }
}
