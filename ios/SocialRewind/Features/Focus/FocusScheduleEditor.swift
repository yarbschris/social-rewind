import FamilyControls
import RewindCore
import SwiftUI

/// Adds or edits a focus schedule: name, days, times and extra apps.
///
/// Saving may wait for the settings PIN, so the form stays open until the change has landed, then
/// closes itself. Cancelling the PIN leaves the form open with the draft.
struct FocusScheduleEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// nil adds a new schedule.
    let id: UUID?

    @State private var draft = FocusSchedule.work()
    @State private var extra = FamilyActivitySelection()
    @State private var loaded = false
    @State private var showPicker = false
    @State private var saving = false
    @State private var deleting = false
    @State private var preset = Preset.work
    @State private var screenTimeStatus = AuthorizationCenter.shared.authorizationStatus

    enum Preset: CaseIterable { case work, sleep, custom }

    var body: some View {
        let problem = self.problem
        Form {
            if id == nil {
                Section("Start from") {
                    HStack(spacing: 8) {
                        ForEach(Preset.allCases, id: \.self) { item in presetButton(item) }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                TextField("Name", text: $draft.name)
                    .font(AppFont.body)
            }

            Section {
                WeekdayPicker(days: $draft.window.weekdays)
                DatePicker("Starts", selection: time(\.start), displayedComponents: .hourAndMinute)
                DatePicker("Ends", selection: time(\.end), displayedComponents: .hourAndMinute)
            } header: {
                Text("When")
            } footer: {
                if draft.window.crossesMidnight && draft.window.start != draft.window.end {
                    Text("Ends the next morning. Days are the nights it starts on.")
                }
            }

            Section {
                HStack {
                    RowLabel(title: "\(Platform.instagram.displayName)",
                             subtitle: BuildFeatures.screenTime ? "The app and Social Rewind's view" : "In Social Rewind")
                    Spacer()
                    Text("Always").font(AppFont.caption).foregroundStyle(Palette.secondary)
                }
                if BuildFeatures.screenTime {
                    if screenTimeStatus == .approved {
                        Button {
                            showPicker = true
                        } label: {
                            HStack {
                                RowLabel(title: "Also lock", subtitle: extraAppsSummary(extra) ?? "None")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.chevron)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button("Allow Screen Time access to lock other apps") {
                            Task {
                                try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                                screenTimeStatus = AuthorizationCenter.shared.authorizationStatus
                            }
                        }
                    }
                }
            } header: {
                Text("Locks")
            } footer: {
                if BuildFeatures.screenTime {
                    Text("Pick any apps, categories like Games, or websites. Social Rewind can't see which ones you chose. They open during a break.")
                }
            }

            if model.settingsPin == nil {
                Section {
                    NavigationLink {
                        SettingsPinView()
                    } label: {
                        RowLabel(title: "Set a settings PIN", subtitle: "Needed for focus schedules: without one, anyone could turn a schedule off or take a break.")
                    }
                }
            }

            if let problem {
                Section { Text(problem).foregroundStyle(.red) }
            }

            Section {
                EmptyView()
            } footer: {
                Text("Saving is free. Later, turning this schedule off, shortening it or taking apps out of it needs your settings PIN.")
            }

            if let id, model.focus.schedule(id) != nil {
                Section {
                    Button("Delete schedule", role: .destructive) {
                        deleting = true
                        model.deleteFocusSchedule(id)
                    }
                } footer: {
                    Text("Needs your settings PIN.")
                }
            }
        }
        .themedForm()
        .navigationTitle(id == nil ? "New schedule" : (draft.name.isEmpty ? "Schedule" : draft.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saving = true
                    model.saveFocusSchedule(trimmed, extraApps: extra)
                    if isSaved { dismiss() }
                }
                .disabled(problem != nil)
            }
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $extra)
        .onAppear(perform: load)
        .onChange(of: isSaved) { _, saved in
            if saving && saved { dismiss() }
        }
        .onChange(of: isDeleted) { _, gone in
            if deleting && gone { dismiss() }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id, let existing = model.focus.schedule(id) {
            draft = existing
            extra = model.focusSelections[id] ?? FamilyActivitySelection()
        } else {
            apply(.work)
        }
    }

    private func apply(_ item: Preset) {
        preset = item
        let fresh: FocusSchedule = switch item {
        case .work: .work()
        case .sleep: .sleep()
        case .custom: .custom()
        }
        // Keep one id for the draft, so switching presets doesn't make a new schedule each time.
        draft = FocusSchedule(id: draft.id, name: fresh.name, window: fresh.window, enabled: true, kind: fresh.kind)
    }

    private func presetButton(_ item: Preset) -> some View {
        let selected = preset == item
        let (title, hint) = switch item {
        case .work: ("Work", "Mon–Fri 9–5")
        case .sleep: ("Sleep", "Nightly 10–7")
        case .custom: ("Custom", "Your times")
        }
        return Button { apply(item) } label: {
            VStack(spacing: 2) {
                Text(title).font(AppFont.text(15, .semibold))
                Text(hint).font(AppFont.text(11, relativeTo: .caption2)).foregroundStyle(Palette.secondary)
            }
            .foregroundStyle(selected ? Color.accentColor : Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(selected ? Palette.iconTile : Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var trimmed: FocusSchedule {
        var s = draft
        s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return s
    }

    private var isSaved: Bool {
        model.focus.schedule(draft.id) == trimmed && (model.focusSelections[draft.id] ?? FamilyActivitySelection()) == extra
    }

    private var isDeleted: Bool { id.map { model.focus.schedule($0) == nil } ?? false }

    private var problem: String? {
        if model.settingsPin == nil, id == nil || model.focus.schedule(draft.id) == nil {
            return "Set a settings PIN first."
        }
        if trimmed.name.isEmpty { return "Give it a name." }
        if let text = WeeklyWindowForm.text(for: draft.window.problem) { return text }
        var proposed = model.focus
        if let index = proposed.schedules.firstIndex(where: { $0.id == draft.id }) {
            proposed.schedules[index] = trimmed
        } else {
            proposed.schedules.append(trimmed)
        }
        if !model.focusFits(proposed) {
            return "That's more schedules than Screen Time allows. Give it the same times as another schedule, or remove one or an unlock time."
        }
        if extra.applicationTokens.count > ShieldState.maxTokens || extra.webDomainTokens.count > ShieldState.maxTokens
            || extra.categoryTokens.count > ShieldState.maxTokens {
            return "Screen Time can lock at most \(ShieldState.maxTokens) apps or websites here. Pick fewer, or pick a category instead."
        }
        return nil
    }

    private func time(_ keyPath: WritableKeyPath<WeeklyWindow, TimeOfDay>) -> Binding<Date> {
        Binding(
            get: { draft.window[keyPath: keyPath].date(on: .now, calendar: .current) ?? .now },
            set: { draft.window[keyPath: keyPath] = TimeOfDay($0, calendar: .current) }
        )
    }
}
