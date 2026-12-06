import RewindCore
import SwiftUI

/// A nightly window when the picked apps and Social Rewind's browser are all locked.
struct SleepModeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sleep = model.sleep
        VStack(alignment: .leading, spacing: 18) {
            ScreenTitle(title: "Sleep", subtitle: "Lock everything at night.")

            // What it does comes first, before any switch.
            explanation

            SectionCard(footer: "Turning it on, or making it longer, is free. Turning it off, or shortening it, needs your settings PIN.") {
                // Refreshes so "On now, until …" appears and goes on time.
                TimelineView(.everyMinute) { _ in
                    ToggleRow(title: "Sleep mode", subtitle: statusLine, isOn: Binding(
                        get: { model.sleep.enabled },
                        set: { on in
                            var new = model.sleep
                            new.enabled = on
                            model.setSleep(new)
                        }))
                }
                RowDivider()
                NavigationRow(title: "Schedule",
                              subtitle: LockCopy.weekdays(sleep.window.weekdays),
                              value: LockCopy.range(sleep.window)) {
                    WeeklyWindowForm(
                        title: "Sleep schedule",
                        window: sleep.window,
                        footer: "Days are the nights it starts on.",
                        extraProblem: { draft in
                            var proposed = model.sleep
                            proposed.window = draft
                            return model.sleepFits(proposed) ? nil : "That's more schedules than Screen Time allows. Use every day, or fewer unlock times."
                        },
                        isSaved: { draft in model.sleep.window == draft },
                        save: { draft in
                            var new = model.sleep
                            new.window = draft
                            model.setSleep(new)
                        })
                }
            }

            if let problem = model.scheduleProblem {
                Text(problem).font(AppFont.caption).foregroundStyle(.red)
            }
        }
        .screenScroll(spacing: 18)
    }

    /// Dark card: what sleep mode locks, in this build.
    private var explanation: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                .accessibilityHidden(true)
            Text("From its start time until its end time:")
                .font(AppFont.text(15, .medium))
                .foregroundStyle(Palette.Hero.text)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(effects, id: \.self) { effect in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.Hero.good)
                        Text(effect).font(AppFont.body).foregroundStyle(Palette.Hero.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("Everything opens again when it ends.")
                .font(AppFont.caption).foregroundStyle(Palette.Hero.tertiary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.Hero.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// "On now, until 07:00" while it's running.
    private var statusLine: String? {
        guard let night = model.sleep.interval(containing: .now, calendar: .current) else { return nil }
        return "On now, until \(LockCopy.moment(night.end))"
    }

    private var platforms: String {
        Platform.allCases.filter(\.isAvailable).map(\.displayName).formatted(.list(type: .and))
    }

    private var effects: [String] {
        var list: [String] = []
        if BuildFeatures.screenTime {
            list.append("The \(platforms) app stays locked, even at its unlock times or if its lock is off.")
            list.append("Post mode can't be started, and a running session ends.")
        }
        list.append("\(platforms) in Social Rewind closes too.")
        return list
    }
}
