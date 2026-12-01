import RewindCore
import SwiftUI

/// A nightly window when the picked apps and Social Rewind's browser are all locked.
struct SleepModeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sleep = model.sleep
        Form {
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LockCopy.range(sleep.window))
                        Text(LockCopy.weekdays(sleep.window.weekdays)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text(footer)
            }
            if let problem = model.scheduleProblem {
                Section {
                    Text(problem).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Sleep mode")
    }

    private var footer: String {
        let what = BuildFeatures.screenTime
            ? "Every app you've locked stays locked, unlock times and post mode included, and the platforms in Social Rewind close too."
            : "The platforms in Social Rewind close."
        return "\(what) Turning it on or making it longer is free. Turning it off, or shortening it, needs your settings PIN."
    }
}
