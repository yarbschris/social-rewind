import RewindCore
import SwiftUI

/// Edits a start time, an end time and weekdays. Used for unlock times and sleep mode.
///
/// Saving may wait for the settings PIN, so the form stays open until `isSaved` reports the
/// change has landed, then closes itself. Cancelling the PIN leaves the form open with the draft.
struct WeeklyWindowForm: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    /// Shown under the days.
    var footer: String?
    /// A problem beyond the window's own (e.g. too many schedules), or nil.
    var extraProblem: (WeeklyWindow) -> String? = { _ in nil }
    let isSaved: (WeeklyWindow) -> Bool
    let save: (WeeklyWindow) -> Void

    @State private var draft: WeeklyWindow
    @State private var saving = false

    init(title: String, window: WeeklyWindow, footer: String? = nil,
         extraProblem: @escaping (WeeklyWindow) -> String? = { _ in nil },
         isSaved: @escaping (WeeklyWindow) -> Bool, save: @escaping (WeeklyWindow) -> Void) {
        self.title = title
        self.footer = footer
        self.extraProblem = extraProblem
        self.isSaved = isSaved
        self.save = save
        _draft = State(initialValue: window)
    }

    var body: some View {
        let saved = isSaved(draft)
        let problem = Self.text(for: draft.problem) ?? extraProblem(draft)
        Form {
            Section {
                DatePicker("Starts", selection: time(\.start), displayedComponents: .hourAndMinute)
                DatePicker("Ends", selection: time(\.end), displayedComponents: .hourAndMinute)
            } footer: {
                if draft.crossesMidnight && draft.start != draft.end {
                    Text("Ends the next day.")
                }
            }
            Section {
                WeekdayPicker(days: $draft.weekdays)
            } header: {
                Text("Days")
            } footer: {
                if let footer { Text(footer) }
            }
            if let problem {
                Section {
                    Text(problem).foregroundStyle(.red)
                }
            }
        }
        .themedForm()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saving = true
                    save(draft)
                    if isSaved(draft) { dismiss() }
                }
                .disabled(problem != nil)
            }
        }
        .onChange(of: saved) { _, isNowSaved in
            if saving && isNowSaved { dismiss() }
        }
    }

    private func time(_ keyPath: WritableKeyPath<WeeklyWindow, TimeOfDay>) -> Binding<Date> {
        Binding(
            get: { draft[keyPath: keyPath].date(on: .now, calendar: .current) ?? .now },
            set: { draft[keyPath: keyPath] = TimeOfDay($0, calendar: .current) }
        )
    }

    static func text(for problem: WeeklyWindow.Problem?) -> String? {
        switch problem {
        case .noDays: "Pick at least one day."
        case .tooShort: "Make it at least \(WeeklyWindow.minimumMinutes) minutes long. Screen Time doesn't allow shorter."
        case nil: nil
        }
    }
}

/// Seven round day buttons, starting from the locale's first weekday.
struct WeekdayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        let calendar = Calendar.current
        HStack {
            ForEach(LockCopy.orderedWeekdays(calendar: calendar), id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { days.remove(day) } else { days.insert(day) }
                } label: {
                    Text(calendar.veryShortWeekdaySymbols[day - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(Circle().fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
                if day != LockCopy.orderedWeekdays(calendar: calendar).last { Spacer(minLength: 0) }
            }
        }
        .padding(.vertical, 4)
    }
}
