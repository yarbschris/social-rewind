import RewindCore
import SwiftUI

/// The times a platform's native app is unlocked. Outside them it stays locked.
struct UnlockWindowsView: View {
    @Environment(AppModel.self) private var model
    let platform: Platform

    var body: some View {
        let windows = model.screenTime(for: platform).unlockWindows
        List {
            Section {
                if windows.isEmpty {
                    Text("None. The \(platform.displayName) app stays locked all day.")
                        .foregroundStyle(.secondary)
                }
                ForEach(windows) { window in
                    NavigationLink {
                        form(title: "Unlock time", window: window, windows: windows)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LockCopy.range(window))
                            Text(LockCopy.weekdays(window.weekdays)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    var remaining = windows
                    remaining.remove(atOffsets: offsets)
                    model.setUnlockWindows(remaining, for: platform)
                }
            } footer: {
                Text("The \(platform.displayName) app is locked except at these times. You can still open it in Social Rewind whenever you like. Adding time needs your settings PIN; removing it doesn't.")
            }
            if let problem = model.scheduleProblem {
                Section {
                    Text(problem).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .themedForm()
        .navigationTitle("Unlock times")
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    form(title: "New unlock time", window: Self.newWindow, windows: windows)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add unlock time")
                .disabled(windows.count >= PlatformScreenTime.maxUnlockWindows)
            }
        }
    }

    static var newWindow: WeeklyWindow {
        WeeklyWindow(start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 12, minute: 30))
    }

    /// Adds `window`, or replaces the one with its id.
    private func merged(_ window: WeeklyWindow, into windows: [WeeklyWindow]) -> [WeeklyWindow] {
        var result = windows
        if let index = result.firstIndex(where: { $0.id == window.id }) { result[index] = window } else { result.append(window) }
        return result
    }

    private func form(title: String, window: WeeklyWindow, windows: [WeeklyWindow]) -> some View {
        WeeklyWindowForm(
            title: title,
            window: window,
            extraProblem: { draft in
                model.unlockWindowsFit(merged(draft, into: windows), for: platform)
                    ? nil : "That's more schedules than Screen Time allows. Use every day, or fewer days."
            },
            isSaved: { draft in model.screenTime(for: platform).unlockWindows.contains(draft) },
            save: { draft in model.setUnlockWindows(merged(draft, into: model.screenTime(for: platform).unlockWindows), for: platform) }
        )
    }
}
