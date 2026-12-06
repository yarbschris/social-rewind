import SwiftUI
import UIKit
import os

/// Colour tokens from the redesign. The handoff gives light values; each token also has a dark
/// value chosen to keep the same contrast, so the app follows the system appearance.
enum Palette {
    static let background = dynamic(light: 0xF4F3EF, dark: 0x0E0E11)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1B1B20)
    static let ink = dynamic(light: 0x17171B, dark: 0xF2F1EC)
    static let secondary = dynamic(light: 0x5C5C66, dark: 0xA3A3AD)
    static let hairline = dynamic(light: 0xEEEDE8, dark: 0x2A2A31)
    static let border = dynamic(light: 0xDAD8D0, dark: 0x34343C)
    static let barBorder = dynamic(light: 0xE2E0D9, dark: 0x2A2A31)
    static let tabInactive = dynamic(light: 0x6B6B75, dark: 0x8E8E99)
    static let chevron = dynamic(light: 0x8A8893, dark: 0x6E6E78)
    static let segmentTrack = dynamic(light: 0xE6E4DD, dark: 0x26262C)
    static let segmentSelected = dynamic(light: 0xFFFFFF, dark: 0x3A3A42)
    static let iconTile = dynamic(light: 0xEEF0FC, dark: 0x232845)

    static let success = dynamic(light: 0x1E6B45, dark: 0x8FD6AE)
    static let successBackground = dynamic(light: 0xE7F4EC, dark: 0x1F3A2C)
    static let warning = dynamic(light: 0x8A4B08, dark: 0xF2C27B)
    static let warningBackground = dynamic(light: 0xFBF0E1, dark: 0x3A2C17)

    static let chip = dynamic(light: 0xF4F3EF, dark: 0x26262C)
    static let chipText = dynamic(light: 0x3A3A42, dark: 0xD0D0D8)

    /// Chart bars: days above the average are darker than days below.
    static let barAbove = dynamic(light: 0xC9C7BF, dark: 0x5A5A64)
    static let barBelow = dynamic(light: 0xE2E0D9, dark: 0x34343C)
    static let averageLine = dynamic(light: 0x8A8893, dark: 0x8A8893)

    /// The dark "hero" cards (today's count). Dark in both appearances.
    enum Hero {
        static let background = dynamic(light: 0x17171B, dark: 0x23232A)
        static let text = Color.white
        static let secondary = Color(hex: 0xB8B8C2)
        static let tertiary = Color(hex: 0x9A9AA6)
        static let bar = Color(hex: 0x4A4A55)
        static let track = Color(hex: 0x33333D)
        static let good = Color(hex: 0x8FD6AE)
        static let goodBackground = Color(hex: 0x1F3A2C)
        static let over = Color(hex: 0xF2C27B)
        static let overBackground = Color(hex: 0x3A2C17)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

/// Space Grotesk for titles and big numbers, Inter for everything else. Sizes scale with Dynamic
/// Type (`relativeTo`).
enum AppFont {
    private static let titleFace = "SpaceGrotesk-Bold"
    private static let numberFace = "SpaceGrotesk-SemiBold"
    private static let regularFace = "Inter-Regular"
    private static let mediumFace = "Inter-Medium"
    private static let semiboldFace = "Inter-SemiBold"

    static func title(_ size: CGFloat = 34) -> Font { .custom(titleFace, size: size, relativeTo: .largeTitle) }
    static func number(_ size: CGFloat) -> Font { .custom(numberFace, size: size, relativeTo: .largeTitle) }

    enum Weight { case regular, medium, semibold }

    static func text(_ size: CGFloat = 15, _ weight: Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let face = switch weight {
        case .regular: regularFace
        case .medium: mediumFace
        case .semibold: semiboldFace
        }
        return .custom(face, size: size, relativeTo: style)
    }

    static let body = text(15)
    static let bodySemibold = text(15, .semibold)
    static let caption = text(13, relativeTo: .footnote)
    static let sectionLabel = text(13, .semibold, relativeTo: .footnote)
    static let chip = text(12, .medium, relativeTo: .caption)

    #if DEBUG
    /// A wrong PostScript name falls back to the system font without any error, so check them.
    static func verifyBundled() {
        let log = Logger(subsystem: "app.socialrewind", category: "Fonts")
        for name in [titleFace, numberFace, regularFace, mediumFace, semiboldFace] where UIFont(name: name, size: 12) == nil {
            log.fault("Bundled font \(name, privacy: .public) didn't load. Check UIAppFonts and Resources/Fonts.")
            assertionFailure("Bundled font \(name) didn't load")
        }
    }
    #endif
}

enum Metrics {
    static let screenPadding: CGFloat = 20
    static let cardRadius: CGFloat = 20
    static let groupRadius: CGFloat = 16
    static let buttonRadius: CGFloat = 14
    static let tileRadius: CGFloat = 12
    static let rowHeight: CGFloat = 52
}
