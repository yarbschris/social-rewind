import SwiftUI

// Shared pieces of the redesign. Screens are ScrollViews of these on `Palette.background`.

/// A screen's large title, with an optional line under it.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?
    var size: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppFont.title(size))
                .tracking(-0.02 * size)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(AppFont.body).foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A white card with 20-point corners and padding.
struct Card<Content: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

/// A section label, a white group of rows, and an optional footer. Separate rows with `RowDivider`.
struct SectionCard<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(AppFont.sectionLabel).foregroundStyle(Palette.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
            if let footer {
                Text(footer).font(AppFont.caption).foregroundStyle(Palette.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Palette.hairline).frame(height: 1) }
}

/// A row's title and optional subtitle.
struct RowLabel: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(AppFont.body).foregroundStyle(Palette.ink)
            if let subtitle {
                Text(subtitle).font(AppFont.caption).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { RowLabel(title: title, subtitle: subtitle) }
            .tint(.accentColor)
            .padding(.vertical, 10)
            .frame(minHeight: Metrics.rowHeight)
    }
}

/// Title on the left, a value on the right.
struct ValueRow: View {
    let title: String
    let value: String
    var valueColor: Color = Palette.secondary

    var body: some View {
        HStack {
            Text(title).font(AppFont.body).foregroundStyle(Palette.ink)
            Spacer(minLength: 12)
            Text(value).font(AppFont.body).foregroundStyle(valueColor).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 10)
        .frame(minHeight: Metrics.rowHeight)
        .accessibilityElement(children: .combine)
    }
}

/// A row that pushes `destination`, with a value and a chevron.
struct NavigationRow<Destination: View>: View {
    let title: String
    var subtitle: String?
    var value: String?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 8) {
                RowLabel(title: title, subtitle: subtitle)
                Spacer(minLength: 12)
                if let value { Text(value).font(AppFont.body).foregroundStyle(Palette.secondary) }
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.chevron)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .frame(minHeight: Metrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A row that runs an action, styled like a navigation row.
struct ActionRow: View {
    let title: String
    var value: String?
    var valueColor: Color = Palette.secondary
    var titleColor: Color = Palette.ink
    var chevron = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(AppFont.body).foregroundStyle(titleColor)
                Spacer(minLength: 12)
                if let value { Text(value).font(AppFont.text(15, .medium)).foregroundStyle(valueColor) }
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.chevron)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: Metrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Full-width accent button, 52 points tall.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.text(16, .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.accentColor.opacity(isEnabled ? 1 : 0.4),
                        in: RoundedRectangle(cornerRadius: Metrics.buttonRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// Full-width outlined button for second choices.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.text(15, .semibold))
            .foregroundStyle(isEnabled ? tint : Palette.secondary)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: Metrics.buttonRadius, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius, style: .continuous))
            )
            .opacity(configuration.isPressed ? 0.7 : (isEnabled ? 1 : 0.6))
    }
}

/// A filter chip.
struct Chip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(AppFont.chip)
            .foregroundStyle(Palette.chipText)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Palette.chip, in: Capsule())
    }
}

/// An outlined capsule ("Coming later").
struct OutlineCapsule: View {
    let text: String
    var body: some View {
        Text(text)
            .font(AppFont.caption)
            .foregroundStyle(Palette.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .overlay(Capsule().strokeBorder(Palette.border, lineWidth: 1))
    }
}

/// A rounded status line with an icon ("App locked. Open it here instead.").
struct StatusPill: View {
    enum Kind { case success, neutral, warning }

    let text: String
    let systemImage: String
    var kind: Kind = .success

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            Text(text).font(AppFont.caption)
            Spacer(minLength: 0)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var foreground: Color {
        switch kind {
        case .success: Palette.success
        case .neutral: Palette.ink
        case .warning: Palette.warning
        }
    }

    private var background: Color {
        switch kind {
        case .success: Palette.successBackground
        case .neutral: Palette.chip
        case .warning: Palette.warningBackground
        }
    }
}

/// Lays chips out in rows, wrapping as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// A two-option segmented control in the redesign's style.
struct SegmentedPicker<Value: Hashable>: View {
    let options: [(label: String, value: Value)]
    @Binding var selection: Value
    /// Stretch the segments to the full width, with taller targets.
    var fills = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(AppFont.text(14, .semibold))
                        .foregroundStyle(selected ? Palette.ink : Palette.secondary)
                        .frame(minWidth: 64, maxWidth: fills ? .infinity : nil, minHeight: fills ? 44 : 36)
                        .padding(.horizontal, 4)
                        .background(selected ? Palette.segmentSelected : .clear,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Palette.segmentTrack, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    /// The redesign's scrolling screen: 20-point side padding on the warm background.
    func screenScroll(spacing: CGFloat = 20, top: CGFloat = 12) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { self }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, top)
                .padding(.bottom, 24)
        }
        .background(Palette.background.ignoresSafeArea())
    }

    /// For the remaining system Forms and Lists (editors, PIN): the redesign's background and accent.
    func themedForm() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.background.ignoresSafeArea())
            .tint(.accentColor)
    }
}
