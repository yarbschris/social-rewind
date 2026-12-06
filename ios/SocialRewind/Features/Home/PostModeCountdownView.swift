import RewindCore
import SwiftUI

/// The 10-second pause before post mode unlocks the real app. Cancel, or leaving Social Rewind,
/// stops it and the app stays locked.
struct PostModeCountdownView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    let platform: Platform

    @State private var remaining = PostModeSettings.countdownSeconds
    @State private var problem: String?

    var body: some View {
        // Shortened to what's left of the daily allowance, if there is one.
        let minutes = model.postModeSessionMinutes(platform) ?? model.screenTime(for: platform).postMode.minutes
        VStack(spacing: 28) {
            Spacer()
            Text("Opening the \(platform.displayName) app")
                .font(AppFont.title(28))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Palette.barBelow, lineWidth: 8)
                Circle()
                    .trim(from: 0, to: CGFloat(remaining) / CGFloat(PostModeSettings.countdownSeconds))
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: remaining)
                Text("\(remaining)")
                    .font(AppFont.number(56).monospacedDigit())
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText(countsDown: true))
            }
            .frame(width: 140, height: 140)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(remaining) seconds")
            Text("Post mode opens the real app for \(minutes) minutes, then locks it again.")
                .font(AppFont.body)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
            if let problem {
                Text(problem).font(AppFont.caption).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer()
            Button(problem == nil ? "Cancel" : "Close") { dismiss() }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.ink))
        }
        .padding(24)
        .background(Palette.background.ignoresSafeArea())
        .task { await runCountdown() }
        .onChange(of: scenePhase) { _, phase in
            // Leaving Social Rewind cancels the countdown.
            if phase == .background { dismiss() }
        }
    }

    private func runCountdown() async {
        while remaining > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            withAnimation { remaining -= 1 }
        }
        if model.startPostMode(platform) {
            dismiss()
            if let url = platform.nativeAppURL { openURL(url) }
        } else {
            problem = "Couldn't start post mode. The \(platform.displayName) app stays locked."
        }
    }
}
