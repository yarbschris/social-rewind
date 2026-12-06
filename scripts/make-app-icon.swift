// Draws the 1024×1024 app icon, the "Frame" mark: crop marks around two rounded rewind chevrons, in
// cream on the app's blue. The same shapes as ios/Shared/BrandMark.swift; keep the two in step.
// Run from the repo root:  swift scripts/make-app-icon.swift
// Writes ios/SocialRewind/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png (opaque, no alpha).
import AppKit

let size = 1024
let out = "ios/SocialRewind/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("Couldn't create the bitmap context")
}

// Background: the app's accent blue, flat.
ctx.setFillColor(color(0x2F4BD8))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Every shape is symmetric about the horizontal centre line, so CoreGraphics' upward y axis
// draws it the same way round as the SVG it came from.
ctx.setFillColor(color(0xF4F3EF))
ctx.setStrokeColor(color(0xF4F3EF))
ctx.setLineCap(.round)
ctx.setLineJoin(.round)

// Crop marks.
let corners = CGMutablePath()
for arm in [[(222, 372), (222, 222), (372, 222)], [(652, 222), (802, 222), (802, 372)],
            [(802, 652), (802, 802), (652, 802)], [(372, 802), (222, 802), (222, 652)]] {
    corners.move(to: CGPoint(x: arm[0].0, y: arm[0].1))
    corners.addLine(to: CGPoint(x: arm[1].0, y: arm[1].1))
    corners.addLine(to: CGPoint(x: arm[2].0, y: arm[2].1))
}
ctx.setLineWidth(56)
ctx.addPath(corners)
ctx.strokePath()

// Two rewind chevrons, rounded by a stroke in the same colour.
let chevrons = CGMutablePath()
for tip in [360, 486] {
    chevrons.move(to: CGPoint(x: tip, y: 512))
    chevrons.addLine(to: CGPoint(x: tip + 140, y: 414))
    chevrons.addLine(to: CGPoint(x: tip + 140, y: 610))
    chevrons.closeSubpath()
}
ctx.setLineWidth(40)
ctx.addPath(chevrons)
ctx.drawPath(using: .fillStroke)

guard let image = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
    fatalError("Couldn't encode the PNG")
}
try FileManager.default.createDirectory(atPath: (out as NSString).deletingLastPathComponent,
                                        withIntermediateDirectories: true)
try png.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
