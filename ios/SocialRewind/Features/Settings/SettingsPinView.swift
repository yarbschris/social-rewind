import RewindCore
import SwiftUI

/// Turn the settings PIN on or off, change it, or cancel a pending reset.
struct SettingsPinView: View {
    @Environment(AppModel.self) private var model
    @State private var settingUp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ScreenTitle(title: "Settings PIN", size: 30)
            if let pin = model.settingsPin {
                onCard(pin)
                if let date = pin.resetDate {
                    ResetRequestedCard(date: date) { model.cancelPinReset() }
                }
                GuardList(title: "Asks for the PIN", active: true,
                          footer: "It's friction, not a lock: whoever holds the phone can still delete the app.")
                SectionCard {
                    ActionRow(title: "Change PIN", chevron: true) { changePin() }
                    RowDivider()
                    ActionRow(title: "Turn off PIN", titleColor: Palette.warning) { model.removePin() }
                }
            } else {
                offCard
                GuardList(title: "Would ask for the PIN", active: false,
                          footer: "If it's forgotten, it can be reset after a 24-hour wait.")
            }
        }
        .screenScroll(spacing: 18, top: 4)
        .navigationTitle("Settings PIN")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { EmptyView() } } // the large title below says it
        .toolbarBackground(Palette.background, for: .navigationBar)
        .sheet(isPresented: $settingUp) {
            PinSetupView(isChange: model.settingsPin != nil)
        }
    }

    private func onCard(_ pin: SettingsPin) -> some View {
        Card(spacing: 14) {
            StatusHeader(icon: "lock", title: "PIN is on",
                         subtitle: pin.length.map { "\($0) digits" } ?? "4 to 6 digits", active: true)
            Text("Loosening a restriction asks for it. Making things stricter never does. After the right PIN, settings stay open for \(Int(SettingsPin.unlockDuration / 60)) minutes, or until you leave the app. Changing or turning off the PIN asks every time.")
                .font(AppFont.body).foregroundStyle(Palette.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var offCard: some View {
        Card {
            StatusHeader(icon: "lock.open", title: "No PIN", subtitle: "Any setting can change at any time", active: false)
            Text("With a PIN, loosening a restriction takes more than an impulse. Making things stricter never asks. A friend can set it for you.")
                .font(AppFont.body).foregroundStyle(Palette.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Button("Turn on PIN") { settingUp = true }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    /// Always asks for the current PIN, even right after it was entered.
    private func changePin() {
        model.requirePin("Enter your current PIN to change it.") { _ in
            // Let the PIN prompt finish closing: a sheet presented while another is still
            // dismissing can be dropped.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                settingUp = true
            }
        }
    }
}

/// The icon tile, title and one line at the top of the PIN screen's card.
private struct StatusHeader: View {
    let icon: String
    let title: String
    let subtitle: String
    let active: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(active ? Color.accentColor : Palette.secondary)
                .frame(width: 44, height: 44)
                .background(active ? Palette.iconTile : Palette.chip,
                            in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.text(18, .semibold, relativeTo: .headline)).foregroundStyle(Palette.ink)
                Text(subtitle).font(AppFont.caption).foregroundStyle(Palette.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Forgot PIN" was used: when the PIN goes, and a way to keep it.
private struct ResetRequestedCard: View {
    let date: Date
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "clock")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Reset requested").font(AppFont.bodySemibold)
                    Text("The PIN will be removed \(date.formatted(.relative(presentation: .named))), on \(date.formatted(date: .abbreviated, time: .shortened)). Entering it before then cancels the reset.")
                        .font(AppFont.caption)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(Palette.warning)
            .accessibilityElement(children: .combine)
            Button("Cancel reset", action: cancel)
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.warningBackground, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
    }
}

/// What the PIN guards, in plain words. Mirrors the `guarded(loosens:)` calls in `AppModel`.
private struct GuardList: View {
    let title: String
    let active: Bool
    let footer: String

    private var items: [String] {
        var items = ["Turning a filter, grayscale or the post counter off, or leaving DMs only or Saved posts only"]
        if BuildFeatures.screenTime {
            items += [
                "Unlocking an app, changing which one is locked, or adding unlock times",
                "Raising or removing a daily limit, or turning on or lengthening post mode",
            ]
        }
        items += ["Turning off, shortening or deleting a focus schedule, or taking apps out of one",
                  "Taking a break from a focus schedule (asked every time)",
                  "Making reminders less frequent", "Changing or turning off this PIN"]
        return items
    }

    var body: some View {
        SectionCard(title: title, footer: footer) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 { RowDivider() }
                HStack(spacing: 12) {
                    Image(systemName: "lock")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(active ? Color.accentColor : Palette.secondary)
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    Text(item).font(AppFont.body).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 48)
            }
        }
    }
}

/// Choose a new PIN, then enter it again.
struct PinSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let isChange: Bool
    @State private var length = 6
    @State private var first: String?
    @State private var alert: String?

    var body: some View {
        NavigationStack {
            PasscodeEntry(title: first == nil ? (isChange ? "Choose a new PIN" : "Choose a PIN") : "Enter it again",
                          subtitle: first == nil
                              ? "It's asked for whenever a restriction gets looser. A friend can set it for you."
                              : "The same \(length) digits, to be sure.",
                          alert: alert,
                          length: length,
                          submit: submit) {
                if first == nil {
                    SegmentedPicker(options: [(label: "4 digits", value: 4), (label: "6 digits", value: 6)],
                                    selection: $length)
                        .accessibilityLabel("PIN length")
                }
            } footer: {
                EmptyView()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Text(first == nil ? "Step 1 of 2" : "Step 2 of 2")
                        .font(AppFont.sectionLabel)
                        .foregroundStyle(Palette.secondary)
                }
            }
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .interactiveDismissDisabled()
        .sensoryFeedback(.selection, trigger: length)
        .onChange(of: length) { _, _ in alert = nil }
    }

    private func submit(_ code: String) -> PasscodeResult {
        guard let first else {
            self.first = code
            alert = nil
            return .next
        }
        guard code == first else {
            self.first = nil
            alert = "The PINs didn't match. Choose one again."
            return .rejected
        }
        model.setPin(code)
        dismiss()
        return .accepted
    }
}

/// Asks for the PIN before a loosening change goes through.
struct PinPromptView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let prompt: PinPrompt
    @State private var alert: String?
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            PasscodeEntry(title: "Enter your PIN",
                          subtitle: prompt.reason,
                          alert: alert,
                          length: model.settingsPin?.length,
                          pausedUntil: model.settingsPin?.pausedUntil,
                          submit: submit) {
                footer
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        model.pinPrompt = nil
                        dismiss()
                    }
                }
            }
            .toolbarBackground(Palette.background, for: .navigationBar)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled()
        .confirmationDialog("Reset the PIN?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Remove PIN in 24 hours", role: .destructive) { model.requestPinReset() }
        } message: {
            Text("The PIN will be removed after a 24-hour wait. Until then, everything stays as it is.")
        }
    }

    @ViewBuilder private var footer: some View {
        if let date = model.settingsPin?.resetDate {
            HStack(spacing: 10) {
                Image(systemName: "clock")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text("The PIN will be removed \(date.formatted(.relative(presentation: .named))). Entering it cancels the reset.")
                    .font(AppFont.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
            .accessibilityElement(children: .combine)
        } else {
            Button("Forgot PIN?") { confirmReset = true }
                .font(AppFont.text(16, .medium))
                .frame(minHeight: 44)
        }
    }

    private func submit(_ pin: String) -> PasscodeResult {
        let (result, alert) = PasscodeResult.settingsPin(model.enterPin(pin))
        self.alert = alert
        if result == .accepted { dismiss() }
        return result
    }
}
