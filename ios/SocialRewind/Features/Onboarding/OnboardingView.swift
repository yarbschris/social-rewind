import FamilyControls
import RewindCore
import SwiftUI
import UserNotifications

/// welcome → Screen Time authorization → pick each platform's app → notifications → done.
/// A dark screen throughout, with a segmented progress bar and a white main button.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    enum Step: Hashable {
        case welcome
        case authorize
        case pick(Platform)
        case notifications
    }

    @State private var step: Step
    @State private var errorMessage: String?

    init(startAt step: Step = .welcome, debugError: Bool = false) {
        _step = State(initialValue: step)
        if debugError {
            _errorMessage = State(initialValue: "Screen Time access is needed to lock apps. Try again, or continue without locking: the filtered view still works, and you can lock apps later.")
        }
    }

    private var platforms: [Platform] { Platform.allCases.filter(\.isAvailable) }

    /// Every step in order, for the progress bar and Back.
    /// The TestFlight preview has no Screen Time, so it skips straight from welcome to the app.
    private var steps: [Step] {
        guard BuildFeatures.screenTime else { return [.welcome] }
        return [.welcome, .authorize] + platforms.map(Step.pick) + [.notifications]
    }

    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProgressSegments(count: steps.count, current: index)
            backButton
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch step {
                    case .welcome: welcome
                    case .authorize: authorize
                    case .pick(let platform): pick(platform)
                    case .notifications: notifications
                    }
                    if let errorMessage {
                        Text(errorMessage).font(AppFont.caption).foregroundStyle(Palette.Hero.over)
                    }
                }
                .padding(.top, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .foregroundStyle(Palette.Hero.text)
        .background(Palette.Hero.background.ignoresSafeArea())
        // Dark throughout, including the status bar and the Screen Time picker sheet, whatever the
        // system appearance. Home follows the system again once onboarding ends.
        .preferredColorScheme(.dark)
        .animation(.default, value: step)
    }

    @ViewBuilder private var backButton: some View {
        if index > 0 {
            Button {
                errorMessage = nil
                step = steps[index - 1]
            } label: {
                Label("Back", systemImage: "chevron.backward").font(AppFont.text(16, .medium))
            }
            .foregroundStyle(Palette.Hero.secondary)
            .frame(minHeight: 44)
            .padding(.top, 8)
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            // The app icon's mark on its blue tile.
            BrandMarkView(color: Color(uiColor: BrandMark.mark))
                .padding(8)
                .frame(width: 72, height: 72)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.top, 24)
            Headline(text: "Social media, minus the bits built to keep you scrolling.", size: 38)
            Message(text: BuildFeatures.screenTime
                    ? "Social Rewind locks the apps on your phone and lets you back in through a filtered view."
                    : "This preview opens social media through a filtered view. Locking the apps themselves comes in a later build.")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(welcomeSteps.enumerated()), id: \.offset) { number, text in
                    HStack(spacing: 12) {
                        Text("\(number + 1)")
                            .font(AppFont.text(13, .semibold, relativeTo: .footnote))
                            .frame(width: 28, height: 28)
                            .background(Color(hex: 0x2A2A33), in: Circle())
                            .accessibilityHidden(true)
                        Text(text).font(AppFont.body)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var welcomeSteps: [String] {
        BuildFeatures.screenTime
            ? ["Pick what to hide", "Lock the app with Screen Time", "Browse the parts you wanted"]
            : ["Pick what to hide", "Browse the parts you wanted"]
    }

    private var authorize: some View {
        VStack(alignment: .leading, spacing: 24) {
            IconTile(systemImage: "hourglass")
            Headline(text: "Allow Screen Time access")
            Message(text: "Social Rewind uses Apple's Screen Time to lock apps. Everything stays on your phone, and nothing is sent anywhere.")
        }
    }

    private func pick(_ platform: Platform) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            IconTile(systemImage: "lock")
            Headline(text: "Select \(platform.displayName)")
            Message(text: "Find \(platform.displayName) in the list and select that app. To lock it in Safari too, also select \((platform.origin.host ?? "").replacingOccurrences(of: "www.", with: "")) under Websites. Social Rewind can't see what you picked, only that it should lock it.")
            AppPickerRow(platform: platform)
                .padding(16)
                .background(Color(hex: 0x2A2A33), in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
        }
    }

    private var notifications: some View {
        VStack(alignment: .leading, spacing: 24) {
            IconTile(systemImage: "bell.badge")
            Headline(text: "Turn on notifications")
            Message(text: "Social Rewind tells you a minute before post mode ends. On some iOS versions, the lock screen also reaches Social Rewind through a notification.")
        }
    }

    // MARK: Buttons

    @ViewBuilder private var footer: some View {
        VStack(spacing: 12) {
            switch step {
            case .welcome:
                WhiteButton(title: "Get started") {
                    if BuildFeatures.screenTime { step = .authorize } else { finish() }
                }
                Text("No accounts. Nothing leaves your phone.")
                    .font(AppFont.caption).foregroundStyle(Palette.Hero.tertiary)
            case .authorize:
                WhiteButton(title: "Continue") { requestScreenTime() }
                if errorMessage != nil {
                    TextButton(title: "Continue without locking") {
                        errorMessage = nil
                        step = .notifications
                    }
                }
            case .pick(let platform):
                WhiteButton(title: "Continue") { advance(from: platform) }
                    .disabled(model.selections[platform]?.applicationTokens.isEmpty ?? true)
                TextButton(title: "Skip \(platform.displayName)") { advance(from: platform) }
            case .notifications:
                WhiteButton(title: "Allow notifications") {
                    Task {
                        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                        finish()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    // MARK: Navigation

    private func requestScreenTime() {
        Task {
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                errorMessage = nil
                if let first = platforms.first { step = .pick(first) } else { step = .notifications }
            } catch {
                errorMessage = "Screen Time access is needed to lock apps. Try again, or continue without locking: the filtered view still works, and you can lock apps later."
            }
        }
    }

    private func advance(from platform: Platform) {
        errorMessage = nil
        if let index = platforms.firstIndex(of: platform), index + 1 < platforms.count {
            step = .pick(platforms[index + 1])
        } else {
            step = .notifications
        }
    }

    private func finish() {
        model.applyShields()
        model.onboardingComplete = true
    }
}

/// One segment per step; steps done or current are white.
private struct ProgressSegments: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(count, 1), id: \.self) { i in
                Capsule().fill(i <= current ? Color.white : Color(hex: 0x3A3A44)).frame(height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

private struct IconTile: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 32, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 72, height: 72)
            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct Headline: View {
    let text: String
    var size: CGFloat = 32

    var body: some View {
        Text(text)
            .font(AppFont.title(size))
            .tracking(-0.02 * size)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Message: View {
    let text: String

    var body: some View {
        Text(text)
            .font(AppFont.text(16))
            .lineSpacing(4)
            .foregroundStyle(Palette.Hero.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The white, full-width main button on the dark screen.
private struct WhiteButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppFont.text(17, .semibold))
                .foregroundStyle(Palette.Hero.background)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Color.white.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct TextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(AppFont.text(15, .medium))
            .foregroundStyle(Palette.Hero.secondary)
            .frame(minHeight: 44)
    }
}
