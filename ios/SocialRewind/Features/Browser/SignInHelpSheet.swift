import RewindCore
import SwiftUI
import UIKit

/// Help for platforms whose two-factor check asks you to approve the login in their own app,
/// which Social Rewind has locked. It can unlock that app just long enough to approve.
struct SignInHelpSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let platform: Platform
    @State private var enteringPin = false
    @State private var problem: String?
    @State private var pinAlert: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("If \(platform.displayName) asks you to approve this login in its app, Social Rewind can unlock the app for a moment.")
                }

                approveSection

                Section {
                    Text("On \(platform.displayName)'s verification page, tap **Try another way** to use a text message, an authenticator app or a backup code instead, if your account has one set up.")
                } header: {
                    Text("Or use another method")
                }
            }
            .themedForm()
            .navigationTitle("Sign-in help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(isPresented: $enteringPin) {
                PasscodeEntry(title: "Enter your PIN",
                              subtitle: "Unlocking \(platform.displayName) needs your settings PIN.",
                              alert: pinAlert,
                              length: model.settingsPin?.length,
                              pausedUntil: model.settingsPin?.pausedUntil,
                              submit: submitPin) { EmptyView() }
                    .toolbarBackground(Palette.background, for: .navigationBar)
            }
        }
    }

    @ViewBuilder private var approveSection: some View {
        Section {
            if model.signInUnlocks.contains(platform) {
                Text("\(platform.displayName) is unlocked. Approve the login there, then come back here. It locks again as soon as you return, or after 15 minutes.")
                openAppButton
            } else if let session = model.lockPolicy.focusSession(at: .now), model.isAppLocked(platform) {
                Text("\(LockCopy.focus(session.label, until: session.end)) locks everything, so the \(platform.displayName) app can't be unlocked now. Try another way below.")
            } else if model.isAppLocked(platform) {
                Button("Unlock \(platform.displayName) to approve") {
                    if model.settingsUnlocked { unlock() } else { enteringPin = true }
                }
                if let problem {
                    Text(problem).font(.footnote).foregroundStyle(.red)
                }
            } else {
                Text("The \(platform.displayName) app isn't locked, so you can approve the login there now.")
                openAppButton
            }
        } header: {
            Text("Approve in the \(platform.displayName) app")
        }
    }

    @ViewBuilder private var openAppButton: some View {
        if let url = platform.nativeAppURL {
            Button("Open \(platform.displayName)") { UIApplication.shared.open(url) }
        }
    }

    private func submitPin(_ pin: String) -> PasscodeResult {
        let (result, alert) = PasscodeResult.settingsPin(model.enterPin(pin))
        pinAlert = alert
        if result == .accepted {
            enteringPin = false
            unlock()
        }
        return result
    }

    private func unlock() {
        if model.unlockForSignIn(platform) {
            problem = nil
            if let url = platform.nativeAppURL { UIApplication.shared.open(url) }
        } else {
            problem = "Couldn't unlock it. Turn off the lock in \(platform.displayName)'s settings instead, then turn it back on after signing in."
        }
    }
}
