import SwiftUI

/// The Social Rewind mark (`BrandMark`) as a SwiftUI view, in the current foreground colour.
struct BrandMarkView: View {
    var color: Color = .white

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let s = side / BrandMark.canvas
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            let shading = GraphicsContext.Shading.color(color)
            context.stroke(Path(BrandMark.corners(scale: s, origin: origin)), with: shading,
                           style: StrokeStyle(lineWidth: BrandMark.cornerStroke * s, lineCap: .round, lineJoin: .round))
            let chevrons = Path(BrandMark.chevrons(scale: s, origin: origin))
            context.fill(chevrons, with: shading)
            context.stroke(chevrons, with: shading,
                           style: StrokeStyle(lineWidth: BrandMark.chevronRounding * s, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
