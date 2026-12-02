import RewindCore
import SwiftUI

/// A nightly window when the picked apps and Social Rewind's browser are all locked.
struct SleepModeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sleep = model.sleep
        Form {
            // What it does comes first, before any switch.
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Lock everything at night", systemImage: "moon.zzz.fill")
                        .font(.headline)
                    Text("While sleep mode is on, from its start time until its end time:")
                        .font(.subheadline)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(effects, id: \.self) { effect in
                            Label(effect, systemImage: "checkmark")
                                .font(.subheadline)
                        }
                    }
                    .foregroundStyle(.secondary)
                    Text("Everything opens again when it ends.")
                        .font(.subheadline)
                }
                .padding(.vertical, 4)
            }

            Section {
                Toggle("Sleep mode", isOn: Binding(
                    get: { model.sleep.enabled },
                    set: { on in
                        var new = model.sleep
                        new.enabled = on
                        model.setSleep(new)
                    }))
                NavigationLink {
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
                } label: {
                    LabeledContent("Schedule") {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(LockCopy.range(sleep.window))
                            Text(LockCopy.weekdays(sleep.window.weekdays)).font(.caption)
                        }
                    }
                }
            } header: {
                // The real time, not the tick's (see PlatformCard).
                TimelineView(.everyMinute) { _ in
                    if let night = model.sleep.interval(containing: .now, calendar: .current) {
                        Text("On now, until \(LockCopy.moment(night.end))")
                    }
                }
            } footer: {
                Text("Turning it on, or making it longer, is free. Turning it off, or shortening it, needs your settings PIN.")
            }
            if let problem = model.scheduleProblem {
                Section {
                    Text(problem).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Sleep mode")
    }

    private var platforms: String {
        Platform.allCases.filter(\.isAvailable).map(\.displayName).formatted(.list(type: .and))
    }

    /// What sleep mode locks, in this build.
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
