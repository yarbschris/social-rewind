import RewindCore
import SwiftUI
import UIKit

/// What a submitted passcode led to. It decides the haptic and whether the code boxes shake.
enum PasscodeResult {
    /// Accepted for good: the PIN unlocked something, or a new PIN was saved.
    case accepted
    /// Accepted, with another step to come, e.g. "Enter it again".
    case next
    /// Wrong or mismatched: shake, buzz, clear.
    case rejected
    /// Wrong, and too many tries, so entry pauses. A warning buzz rather than an error one.
    case paused

    /// The keypad's result for an attempt at the settings PIN, and the warning to show under the
    /// boxes. A pause shows no warning of its own: the keypad counts down from `pausedUntil`.
    static func settingsPin(_ attempt: SettingsPin.Attempt) -> (result: PasscodeResult, alert: String?) {
        switch attempt {
        case .correct: (.accepted, nil)
        case .wrong(let left):
            (.rejected, left == 1 ? "Wrong PIN. 1 try left before a pause." : "Wrong PIN. \(left) tries left before a pause.")
        case .paused: (.paused, nil)
        }
    }
}

/// The PIN screen in the redesign's style: an icon tile, a title, a box per digit, and a number
/// pad of white keys on the warm background that flash blue when tapped (ADR 0017).
///
/// With `length` set it submits as soon as that many digits are in. Without one (a PIN saved
/// before its length was recorded) it shows an OK key once 4 digits are in, and the boxes past
/// the fourth are dashed until reached, since they're optional.
struct PasscodeEntry<Accessory: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    /// A warning under the boxes ("Wrong PIN. 3 tries left before a pause.").
    var alert: String?
    var length: Int?
    /// While this is in the future the keys are disabled and a countdown replaces `alert`.
    var pausedUntil: Date?
    /// Called with the digits once they're all in.
    let submit: (String) -> PasscodeResult
    /// Under the boxes, e.g. the 4 or 6 digit picker.
    @ViewBuilder var accessory: Accessory
    /// Under the keypad, e.g. "Forgot PIN?".
    @ViewBuilder var footer: Footer

    @State private var code = ""
    @State private var shakes = 0
    @State private var accepted = false
    @State private var haptics = PasscodeHaptics()
    /// The key that was just tapped (a digit, or `deleteKey`). It stays lit a moment after the tap.
    @State private var litKey: Int?
    @State private var litTaps = 0
    private static var deleteKey: Int { -1 }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var shortest: Int { SettingsPin.allowedLengths.lowerBound }
    private var maxLength: Int { length ?? SettingsPin.allowedLengths.upperBound }

    var body: some View {
        GeometryReader { geo in
            // 667- and 812-point phones drop the icon and use shorter keys.
            let compact = geo.size.height < 680
            // Ticks once a second so a pause counts down and ends on its own.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let now = Date.now
                content(compact: compact, pausedUntil: pausedUntil.flatMap { $0 > now ? $0 : nil })
            }
        }
        .background(Palette.background.ignoresSafeArea())
        // The keypad has a fixed height, so accessibility sizes would push the text into it.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear { haptics.prepare() }
        .onChange(of: length) { _, _ in
            // Turning the PIN off clears its length while the sheet closes: keep the blue boxes.
            guard !accepted else { return }
            code = ""
        }
    }

    private func content(compact: Bool, pausedUntil pause: Date?) -> some View {
        VStack(spacing: 0) {
            header(compact: compact, paused: pause != nil)
            boxes(compact: compact, paused: pause != nil)
                .padding(.top, compact ? 20 : 28)
                .modifier(Shake(shakes: shakes))
            alertPill(pause: pause)
                .frame(minHeight: compact ? 34 : 40, alignment: .top)
                .padding(.top, 14)
            accessory
            Spacer(minLength: 12)
            keypad(compact: compact, paused: pause != nil)
            footer
                .frame(maxWidth: .infinity)
                .padding(.top, compact ? 6 : 12)
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.top, compact ? 0 : 12)
        .padding(.bottom, compact ? 8 : 16)
    }

    private func header(compact: Bool, paused: Bool) -> some View {
        VStack(spacing: 0) {
            if !compact {
                Image(systemName: paused ? "timer" : "lock")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(paused ? Palette.warning : Color.accentColor)
                    .frame(width: 56, height: 56)
                    .background(paused ? Palette.warningBackground : Palette.iconTile,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                    .padding(.bottom, 18)
            }
            Text(title)
                .font(AppFont.title(compact ? 24 : 28))
                .tracking(compact ? -0.48 : -0.56)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(AppFont.body)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 300)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, compact ? 6 : 8)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Boxes

    private func boxes(compact: Bool, paused: Bool) -> some View {
        let width: CGFloat = maxLength == 4 ? 56 : (compact ? 42 : 44)
        return HStack(spacing: maxLength == 4 ? 12 : 8) {
            ForEach(0..<maxLength, id: \.self) { i in
                box(i, width: width, height: compact ? 52 : 56, paused: paused)
            }
        }
        .opacity(paused ? 0.45 : 1)
        .accessibilityElement()
        .accessibilityLabel(length == nil ? "\(code.count) digits entered" : "\(code.count) of \(maxLength) digits entered")
    }

    private func box(_ i: Int, width: CGFloat, height: CGFloat, paused: Bool) -> some View {
        let filled = i < code.count || accepted
        let current = !paused && !accepted && i == code.count
        let optional = length == nil && i >= Self.shortest && i > code.count
        let highlighted = accepted || current
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return shape
            .fill(optional ? Color.clear : Palette.surface)
            .overlay {
                shape.strokeBorder(highlighted ? Color.accentColor : Palette.border,
                                   style: StrokeStyle(lineWidth: highlighted ? 2 : 1.5, dash: optional ? [4, 3] : []))
            }
            .overlay {
                Circle()
                    .fill(accepted ? Color.accentColor : Palette.ink)
                    .frame(width: 12, height: 12)
                    .scaleEffect(filled ? 1 : 0.01)
                    .opacity(filled ? 1 : 0)
            }
            .frame(width: width, height: height)
            .animation(.easeOut(duration: 0.12), value: filled)
            .animation(.easeOut(duration: 0.15), value: highlighted)
    }

    @ViewBuilder private func alertPill(pause: Date?) -> some View {
        let text: String? = if let pause {
            "Too many tries. Try again in \(Self.countdown(to: pause))."
        } else {
            alert
        }
        if let text {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
                Text(text)
                    .font(AppFont.caption)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.warning)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.warningBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    /// "0:42"
    static func countdown(to date: Date, now: Date = .now) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now).rounded(.up)))
        return Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }

    // MARK: Keypad

    private func keypad(compact: Bool, paused: Bool) -> some View {
        let rows: [[Key]] = [
            [.digit(1), .digit(2), .digit(3)],
            [.digit(4), .digit(5), .digit(6)],
            [.digit(7), .digit(8), .digit(9)],
            [length == nil && code.count >= Self.shortest ? .ok : .blank,
             .digit(0),
             code.isEmpty || accepted ? .blank : .delete],
        ]
        let height: CGFloat = compact ? 54 : 60
        let spacing: CGFloat = compact ? 8 : 10
        return Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(rows[r].indices, id: \.self) { c in
                        key(rows[r][c], height: height, compact: compact)
                    }
                }
            }
        }
        // While paused the keys do nothing, so no attempt (and no buzz) can be made.
        .disabled(paused || accepted)
        .opacity(paused ? 0.4 : 1)
    }

    private enum Key: Equatable {
        case digit(Int)
        case delete, ok, blank
    }

    @ViewBuilder private func key(_ key: Key, height: CGFloat, compact: Bool) -> some View {
        switch key {
        case .digit(let n):
            Button { type(n) } label: {
                Text("\(n)")
                    .font(AppFont.number(compact ? 26 : 28))
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            }
            .buttonStyle(KeyStyle(fill: Palette.surface, lit: litKey == n))
            .accessibilityLabel("\(n)")
        case .ok:
            Button { finish() } label: {
                Text("OK")
                    .font(AppFont.text(17, .semibold))
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            }
            .buttonStyle(KeyStyle(fill: .accentColor, text: .white, litFill: Color.accentColor.opacity(0.8)))
        case .delete:
            Button { delete() } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: compact ? 22 : 24))
                    .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            }
            .buttonStyle(KeyStyle(fill: .clear, litFill: Palette.iconTile, litText: .accentColor,
                                  lit: litKey == Self.deleteKey))
            .accessibilityLabel("Delete")
        case .blank:
            Color.clear
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .accessibilityHidden(true)
        }
    }

    // MARK: Input

    private func type(_ n: Int) {
        guard code.count < maxLength, !accepted else { return }
        code.append(String(n))
        haptics.digit()
        light(n)
        if let length, code.count == length {
            // Let the last box fill before the screen reacts.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                finish()
            }
        }
    }

    private func delete() {
        guard !code.isEmpty else { return }
        code.removeLast()
        haptics.delete()
        light(Self.deleteKey)
    }

    /// Lights `key` at once, holds it, then fades it out. A quick tap is over before the press
    /// highlight shows, so this is what makes each tap visible.
    private func light(_ key: Int) {
        litKey = key
        litTaps += 1
        let tap = litTaps
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard litTaps == tap else { return } // another key took over
            litKey = nil
        }
    }

    private func finish() {
        guard !code.isEmpty, !accepted else { return }
        let result = submit(code)
        haptics.result(result)
        switch result {
        case .accepted:
            // The sheet is already closing: the boxes turn blue as it goes.
            accepted = true
            return
        case .rejected, .paused:
            // The buzz still plays with Reduce Motion; only the shake is left out.
            if !reduceMotion { withAnimation(.default) { shakes += 1 } }
        case .next:
            break
        }
        code = ""
    }
}

extension PasscodeEntry where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil, alert: String? = nil, length: Int?,
         pausedUntil: Date? = nil, submit: @escaping (String) -> PasscodeResult,
         @ViewBuilder footer: () -> Footer) {
        self.init(title: title, subtitle: subtitle, alert: alert, length: length, pausedUntil: pausedUntil,
                  submit: submit, accessory: { EmptyView() }, footer: footer)
    }
}

/// The keypad's haptics. UIKit generators rather than `.sensoryFeedback`: the success buzz has to
/// play even though the sheet is dismissed in the same moment. They're kept and prepared so a tap
/// doesn't wait for the Taptic Engine to wake.
///
/// - Digit: a full medium tap. Delete: a sharp rigid tap, so it feels different.
/// - Next step: heavy. Wrong: error. The try that starts a pause: warning. Right: success.
@MainActor
private final class PasscodeHaptics {
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notification = UINotificationFeedbackGenerator()

    func prepare() {
        medium.prepare()
        rigid.prepare()
        notification.prepare()
    }

    func digit() {
        medium.impactOccurred(intensity: 1)
        medium.prepare()
        notification.prepare()
    }

    func delete() {
        rigid.impactOccurred(intensity: 0.85)
        rigid.prepare()
    }

    func result(_ result: PasscodeResult) {
        switch result {
        case .accepted: notification.notificationOccurred(.success)
        case .next: heavy.impactOccurred(intensity: 1)
        case .rejected: notification.notificationOccurred(.error)
        case .paused: notification.notificationOccurred(.warning)
        }
        medium.prepare()
        notification.prepare()
    }
}

/// A key: a rounded tile that lights up in the accent while pressed, and for a moment after a tap
/// (`lit`). It lights at once and fades out slowly.
private struct KeyStyle: ButtonStyle {
    var fill: Color
    var text: Color = Palette.ink
    var litFill: Color = .accentColor
    var litText: Color = .white
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let on = configuration.isPressed || lit
        return configuration.label
            .foregroundStyle(on ? litText : text)
            .background(shape.fill(on ? litFill : fill))
            .scaleEffect(on ? 0.96 : 1)
            .contentShape(shape)
            .animation(on ? nil : .easeOut(duration: 0.4), value: on)
    }
}

/// A side-to-side shake for a wrong passcode.
private struct Shake: GeometryEffect {
    var shakes: Int
    var animatableData: CGFloat

    init(shakes: Int) {
        self.shakes = shakes
        animatableData = CGFloat(shakes)
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}
