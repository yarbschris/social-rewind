import RewindCore
import SwiftUI

/// Settings for one platform, generated from its rule pack. Every control calls the model's
/// setters, so loosening changes still ask for the settings PIN (ADR 0005).
struct PlatformSettingsView: View {
    @Environment(AppModel.self) private var model
    let platform: Platform
    @State private var showSignInHelp = false

    var body: some View {
        Group {
            if let loaded = model.rulePack(for: platform) {
                content(loaded)
            } else {
                ContentUnavailableView("No filter rules", systemImage: "exclamationmark.shield")
                    .background(Palette.background.ignoresSafeArea())
            }
        }
        .navigationTitle(platform.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { EmptyView() } } // the large title below says it
        .toolbarBackground(Palette.background, for: .navigationBar)
        .sheet(isPresented: $showSignInHelp) {
            SignInHelpSheet(platform: platform)
        }
    }

    private func content(_ loaded: LoadedRulePack) -> some View {
        let pack = loaded.pack
        let settings = model.settings(for: platform)
        let effective = settings.effectiveFeatures(for: pack)
        let mode = settings.effectiveMode(for: pack)

        return VStack(alignment: .leading, spacing: 18) {
            ScreenTitle(title: platform.displayName, size: 30)

            modeGrid(loaded, selected: mode)

            if pack.modes?[mode]?.home.contains("{username}") == true {
                UsernameCard(platform: platform)
            }

            if BuildFeatures.screenTime {
                AppLockSection(platform: platform)
            }

            featureCard("Content", group: .content, loaded: loaded, effective: effective)
            featureCard("Ads and recommendations", group: .ads, loaded: loaded, effective: effective)

            SectionCard(title: "Wellbeing") {
                ToggleRow(title: "Grayscale", isOn: settingBinding(\.grayscale))
                RowDivider()
                ToggleRow(title: "Post counter", isOn: settingBinding(\.postCounter))
                RowDivider()
                ReminderControls()
            }

            DailyLimitCard(platform: platform)

            if ShortcutPlatform(rawValue: platform.rawValue) != nil {
                HomeScreenShortcutCard(platform: platform)
            }

            SectionCard(title: "Sign-in",
                        footer: "If \(platform.displayName) wants you to approve the login in its app, Social Rewind can unlock it for a moment.") {
                ActionRow(title: "Trouble signing in?", chevron: true) { showSignInHelp = true }
            }

            SectionCard(title: "Filter rules", footer: "Automatic rule updates are in the Settings tab.") {
                ValueRow(title: "Rules version", value: "r\(pack.revision)")
            }
        }
        .screenScroll(spacing: 18, top: 4)
    }

    /// Normal plus the pack's modes, two to a row; the selected one filled with the accent.
    private func modeGrid(_ loaded: LoadedRulePack, selected: String) -> some View {
        let pack = loaded.pack
        let options = [(PlatformSettings.normalMode, "Normal")] + loaded.listedModes.map { ($0, pack.modes?[$0]?.title ?? $0) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Mode").font(AppFont.sectionLabel).foregroundStyle(Palette.secondary).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(options, id: \.0) { id, title in
                    let isSelected = id == selected
                    Button {
                        model.updateSettings(for: platform) { $0.mode = id }
                    } label: {
                        Text(title)
                            .font(AppFont.text(14, .semibold))
                            .foregroundStyle(isSelected ? .white : Palette.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                                    .strokeBorder(isSelected ? .clear : Palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            Text(pack.modes?[selected]?.description ?? "Pick exactly what to hide below.")
                .font(AppFont.caption).foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func featureCard(_ title: String, group: RulePack.FeatureGroup,
                             loaded: LoadedRulePack, effective: [String: Bool]) -> some View {
        let features = loaded.features(in: group)
        if !features.isEmpty {
            SectionCard(title: title) {
                ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                    if index > 0 { RowDivider() }
                    if feature.def.isAvailable {
                        ToggleRow(title: feature.def.title, subtitle: feature.def.description, isOn: Binding(
                            get: { effective[feature.id] ?? false },
                            set: { value in model.updateSettings(for: platform) { $0.features[feature.id] = value } }
                        ))
                    } else {
                        HStack {
                            RowLabel(title: feature.def.title, subtitle: feature.def.description)
                            Spacer(minLength: 12)
                            Text("Coming soon").font(AppFont.caption).foregroundStyle(Palette.secondary)
                        }
                        .padding(.vertical, 10)
                        .frame(minHeight: Metrics.rowHeight)
                        .opacity(0.6)
                    }
                }
            }
        }
    }

    private func settingBinding<T>(_ keyPath: WritableKeyPath<PlatformSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings(for: platform)[keyPath: keyPath] },
            set: { value in model.updateSettings(for: platform) { $0[keyPath: keyPath] = value } }
        )
    }
}

/// A row with a title and a menu picker on the right.
struct MenuPickerRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(label: String, value: Value)]

    var body: some View {
        HStack {
            Text(title).font(AppFont.body).foregroundStyle(Palette.ink)
            Spacer(minLength: 12)
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(.accentColor)
        }
        .frame(minHeight: Metrics.rowHeight)
    }
}

/// Modes like "Saved posts only" land on "/{username}/saved/", so they need the account handle.
/// The engine can also learn it from the page, but the user can always set it here.
private struct UsernameCard: View {
    @Environment(AppModel.self) private var model
    let platform: Platform
    @State private var draft = ""
    @State private var invalid = false

    var body: some View {
        SectionCard(title: "Your \(platform.displayName) username", footer: "Needed to open your saved posts. Stays on this iPhone.") {
            TextField("username", text: $draft)
                .font(AppFont.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .submitLabel(.done)
                .onSubmit(save)
                .frame(minHeight: Metrics.rowHeight)
            if invalid {
                Text("Use letters, numbers, periods and underscores (up to 30).")
                    .font(AppFont.caption).foregroundStyle(.red).padding(.bottom, 12)
            }
        }
        .onAppear { draft = model.username(for: platform) ?? "" }
        .onChange(of: draft) { _, _ in invalid = false }
        .onDisappear(perform: save)
    }

    private func save() {
        guard draft != (model.username(for: platform) ?? "") else { return }
        invalid = !model.setUsername(draft, for: platform)
    }
}

/// How to put "Open <platform> in Social Rewind" on the Home Screen. The app can't add the icon
/// itself: only the Shortcuts app can, so this explains the steps and opens a new shortcut there.
/// UNVERIFIED (roadmap 0.7): the labels below match what Shortcuts shows.
private struct HomeScreenShortcutCard: View {
    @Environment(\.openURL) private var openURL
    let platform: Platform

    /// Documented in Apple's Shortcuts User Guide ("Run a shortcut from a URL"): opens a new, empty shortcut.
    private static let newShortcutURL = URL(string: "shortcuts://create-shortcut")!

    var body: some View {
        SectionCard(title: "Home Screen shortcut",
                    footer: "Put \(platform.displayName) on your Home Screen so it opens here. You can also say “Open \(platform.displayName) in Social Rewind” to Siri, or use it with the Action button.") {
            VStack(alignment: .leading, spacing: 6) {
                Text("1. Tap **New shortcut** below.")
                Text("2. Search for **Social Rewind** and add its **Open in Social Rewind** action. Check that it says \(platform.displayName).")
                Text("3. Open the menu under the shortcut's name at the top and choose **Add to Home Screen**. You can pick its name and icon there.")
            }
            .font(AppFont.text(14))
            .foregroundStyle(Palette.ink)
            .padding(.vertical, 14)
            RowDivider()
            ActionRow(title: "New shortcut", titleColor: .accentColor) { openURL(Self.newShortcutURL) }
        }
    }
}

/// Minutes a day in this platform's filtered browser. Raising or removing it asks for the PIN.
private struct DailyLimitCard: View {
    @Environment(AppModel.self) private var model
    let platform: Platform

    var body: some View {
        SectionCard(title: "Time limit",
                    footer: "Time in \(platform.displayName) here in Social Rewind. When it's used up, \(platform.displayName) closes until midnight.\(BuildFeatures.screenTime ? " Post mode doesn't count." : "")") {
            MenuPickerRow(title: "Daily limit",
                          selection: Binding(get: { model.screenTime(for: platform).dailyLimitMinutes },
                                             set: { model.setDailyLimit($0, for: platform) }),
                          options: PlatformScreenTime.dailyLimits.map { ($0 == 0 ? "Off" : Self.duration($0), $0) })
            RowDivider()
            ValueRow(title: "Used today", value: Self.duration(Int(model.usedToday(platform) / 60)))
        }
    }

    static func duration(_ minutes: Int) -> String {
        minutes < 60 || minutes % 60 != 0
            ? (minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min")
            : "\(minutes / 60) h"
    }
}

/// Scroll reminders: a switch, then how often. Goes through `setReminders`, so making reminders
/// less frequent asks for the PIN.
private struct ReminderControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ToggleRow(title: "Scroll reminders", isOn: reminder(\.enabled))
        if model.reminders.enabled {
            RowDivider()
            Stepper(value: reminder(\.everyPosts), in: 0...500, step: 10) {
                Text(model.reminders.everyPosts == 0 ? "No post reminder" : "Every \(model.reminders.everyPosts) posts")
                    .font(AppFont.body).foregroundStyle(Palette.ink)
            }
            .frame(minHeight: Metrics.rowHeight)
            RowDivider()
            Stepper(value: reminder(\.everyMinutes), in: 0...120, step: 5) {
                Text(model.reminders.everyMinutes == 0 ? "No time reminder" : "Every \(model.reminders.everyMinutes) minutes")
                    .font(AppFont.body).foregroundStyle(Palette.ink)
            }
            .frame(minHeight: Metrics.rowHeight)
        }
    }

    private func reminder<T>(_ keyPath: WritableKeyPath<ReminderSettings, T>) -> Binding<T> {
        Binding(
            get: { model.reminders[keyPath: keyPath] },
            set: { value in
                var new = model.reminders
                new[keyPath: keyPath] = value
                model.setReminders(new)
            }
        )
    }
}
