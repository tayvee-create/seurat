import SwiftUI

/// Colourful hand-drawn icons for the Tools group, drawn on a 20 × 20 grid and
/// scaled to whatever size they're shown at.
struct ToolIcon: View {
    enum Kind {
        case pencil, fill, text, eraser, colorPicker, magnifier
    }

    let kind: Kind

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 20, y: size.height / 20)
            switch kind {
            case .pencil: Self.drawPencil(in: &context)
            case .fill: Self.drawBucket(in: &context)
            case .text: Self.drawText(in: &context)
            case .eraser: Self.drawEraser(in: &context)
            case .colorPicker: Self.drawEyedropper(in: &context)
            case .magnifier: Self.drawMagnifier(in: &context)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Palette

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    private static let outline = rgb(0x3A3A3A)

    /// Rotates the context about the icon's centre so a tool can be drawn lying
    /// horizontally, centred on the origin.
    private static func lyingDiagonally(_ context: inout GraphicsContext, degrees: Double, offset: CGPoint = CGPoint(x: 10, y: 10)) {
        context.translateBy(x: offset.x, y: offset.y)
        context.rotate(by: .degrees(degrees))
    }

    private static func vertical(_ colors: [Color], from top: CGFloat, to bottom: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom))
    }

    // MARK: Pencil

    /// A yellow pencil, point to the bottom left.
    private static func drawPencil(in context: inout GraphicsContext) {
        var c = context
        lyingDiagonally(&c, degrees: -45)
        let h: CGFloat = 2.9  // half width

        // Body, with three facets.
        let body = Path(CGRect(x: -4.5, y: -h, width: 10.5, height: 2 * h))
        c.fill(body, with: vertical([rgb(0xFFE680), rgb(0xFFC926), rgb(0xE39400)], from: -h, to: h))
        for y in [-h / 3, h / 3] {
            c.stroke(Path { $0.move(to: CGPoint(x: -4.5, y: y)); $0.addLine(to: CGPoint(x: 6, y: y)) },
                     with: .color(rgb(0xC77F00).opacity(0.6)), lineWidth: 0.4)
        }

        // Sharpened wood and graphite point.
        let wood = Path { p in
            p.move(to: CGPoint(x: -4.5, y: -h)); p.addLine(to: CGPoint(x: -10.5, y: 0)); p.addLine(to: CGPoint(x: -4.5, y: h)); p.closeSubpath()
        }
        c.fill(wood, with: vertical([rgb(0xF6DDB4), rgb(0xD9AE73)], from: -h, to: h))
        let lead = Path { p in
            p.move(to: CGPoint(x: -8.2, y: -0.95)); p.addLine(to: CGPoint(x: -10.5, y: 0)); p.addLine(to: CGPoint(x: -8.2, y: 0.95)); p.closeSubpath()
        }
        c.fill(lead, with: .color(rgb(0x404040)))

        // Metal ferrule and pink eraser.
        c.fill(Path(CGRect(x: 6, y: -h, width: 2.2, height: 2 * h)), with: vertical([rgb(0xF2F2F2), rgb(0xA8A8A8), rgb(0x8A8A8A)], from: -h, to: h))
        c.stroke(Path { $0.move(to: CGPoint(x: 7.1, y: -h)); $0.addLine(to: CGPoint(x: 7.1, y: h)) }, with: .color(rgb(0x7A7A7A)), lineWidth: 0.4)
        let eraser = Path(roundedRect: CGRect(x: 8.2, y: -h, width: 2.6, height: 2 * h), cornerRadii: RectangleCornerRadii(bottomTrailing: 1.4, topTrailing: 1.4))
        c.fill(eraser, with: vertical([rgb(0xFFB3C6), rgb(0xF06A8E)], from: -h, to: h))

        // One outline round the whole pencil keeps it crisp on light and dark ribbons.
        let silhouette = Path { p in
            p.move(to: CGPoint(x: -10.5, y: 0)); p.addLine(to: CGPoint(x: -4.5, y: -h)); p.addLine(to: CGPoint(x: 9.4, y: -h))
            p.addQuadCurve(to: CGPoint(x: 10.8, y: -h + 1.4), control: CGPoint(x: 10.8, y: -h))
            p.addLine(to: CGPoint(x: 10.8, y: h - 1.4))
            p.addQuadCurve(to: CGPoint(x: 9.4, y: h), control: CGPoint(x: 10.8, y: h))
            p.addLine(to: CGPoint(x: -4.5, y: h)); p.closeSubpath()
        }
        c.stroke(silhouette, with: .color(outline.opacity(0.75)), lineWidth: 0.6)
    }

    // MARK: Fill

    /// A tipped paint bucket pouring a drop of blue paint.
    private static func drawBucket(in context: inout GraphicsContext) {
        var c = context
        lyingDiagonally(&c, degrees: 35, offset: CGPoint(x: 8.4, y: 10.6))

        // Handle behind the bucket.
        c.stroke(Path { p in p.addArc(center: CGPoint(x: 0, y: -3.6), radius: 4.9, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) },
                 with: .color(rgb(0x6E7781)), lineWidth: 0.9)

        // Body: slightly tapered, metal grey.
        let body = Path { p in
            p.move(to: CGPoint(x: -5.2, y: -3.6)); p.addLine(to: CGPoint(x: 5.2, y: -3.6))
            p.addLine(to: CGPoint(x: 4.2, y: 5.6))
            p.addQuadCurve(to: CGPoint(x: -4.2, y: 5.6), control: CGPoint(x: 0, y: 6.8))
            p.closeSubpath()
        }
        c.fill(body, with: .linearGradient(Gradient(colors: [rgb(0xC9D1DA), rgb(0xF4F7FA), rgb(0x9AA5B1)]),
                                         startPoint: CGPoint(x: -5, y: 0), endPoint: CGPoint(x: 5, y: 0)))
        c.stroke(body, with: .color(outline.opacity(0.7)), lineWidth: 0.6)

        // Open top with paint inside.
        let rim = Path(ellipseIn: CGRect(x: -5.2, y: -5, width: 10.4, height: 2.8))
        c.fill(rim, with: .color(rgb(0x2F7DE1)))
        c.stroke(rim, with: .color(outline.opacity(0.7)), lineWidth: 0.6)

        // Paint spilling over the lip.
        let spill = Path { p in
            p.move(to: CGPoint(x: 3.6, y: -4.6))
            p.addQuadCurve(to: CGPoint(x: 6.4, y: -2.8), control: CGPoint(x: 6.2, y: -4.8))
            p.addQuadCurve(to: CGPoint(x: 4.9, y: -3.1), control: CGPoint(x: 5.6, y: -2.4))
            p.closeSubpath()
        }
        c.fill(spill, with: .color(rgb(0x2F7DE1)))

        // A falling drop, drawn upright.
        let drop = Path { p in
            p.move(to: CGPoint(x: 16.3, y: 10.6))
            p.addQuadCurve(to: CGPoint(x: 18.6, y: 15.4), control: CGPoint(x: 18.6, y: 13.2))
            p.addArc(center: CGPoint(x: 16.3, y: 15.4), radius: 2.3, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            p.addQuadCurve(to: CGPoint(x: 16.3, y: 10.6), control: CGPoint(x: 14, y: 13.2))
        }
        context.fill(drop, with: .linearGradient(Gradient(colors: [rgb(0x6FB2FF), rgb(0x1F63C6)]),
                                                 startPoint: CGPoint(x: 15, y: 11), endPoint: CGPoint(x: 18, y: 18)))
        context.fill(Path(ellipseIn: CGRect(x: 15.1, y: 14.1, width: 1.1, height: 1.6)), with: .color(.white.opacity(0.7)))
    }

    // MARK: Text

    /// A bold serif capital A.
    private static func drawText(in context: inout GraphicsContext) {
        let letter = Text("A")
            .font(.system(size: 19, weight: .heavy, design: .serif))
            .foregroundColor(rgb(0x2A62C9))
        context.draw(letter, at: CGPoint(x: 10, y: 10.6), anchor: .center)
    }

    // MARK: Eraser

    /// A two-tone block eraser with a little depth.
    private static func drawEraser(in context: inout GraphicsContext) {
        var c = context
        lyingDiagonally(&c, degrees: -35, offset: CGPoint(x: 9.6, y: 9.4))
        let top = CGRect(x: -7.6, y: -3.4, width: 15.2, height: 6.2)

        // Side face, peeking out below.
        let side = Path(roundedRect: top.offsetBy(dx: 0, dy: 1.8), cornerRadius: 1.4)
        c.fill(side, with: .color(rgb(0xB8405F)))
        c.stroke(side, with: .color(outline.opacity(0.7)), lineWidth: 0.6)

        // Top face: pink rubber with a pale blue band.
        let face = Path(roundedRect: top, cornerRadius: 1.4)
        c.fill(face, with: vertical([rgb(0xFF9CB5), rgb(0xF0577F)], from: top.minY, to: top.maxY))
        var band = c
        band.clip(to: face)
        band.fill(Path(CGRect(x: 1.2, y: top.minY, width: 6.4, height: top.height + 2)),
                  with: vertical([rgb(0xE8F3FF), rgb(0x9CC6F2)], from: top.minY, to: top.maxY))
        c.stroke(face, with: .color(outline.opacity(0.7)), lineWidth: 0.6)
        c.stroke(Path { $0.move(to: CGPoint(x: 1.2, y: top.minY)); $0.addLine(to: CGPoint(x: 1.2, y: top.maxY)) },
                 with: .color(outline.opacity(0.45)), lineWidth: 0.5)
    }

    // MARK: Colour picker

    /// An eyedropper, tip to the bottom left, with a bead of colour at the tip.
    private static func drawEyedropper(in context: inout GraphicsContext) {
        var c = context
        lyingDiagonally(&c, degrees: -45)

        // Glass tube and tapered tip.
        let glass = Path { p in
            p.move(to: CGPoint(x: -10.2, y: -0.5)); p.addLine(to: CGPoint(x: -6, y: -1.7)); p.addLine(to: CGPoint(x: 3, y: -1.7))
            p.addLine(to: CGPoint(x: 3, y: 1.7)); p.addLine(to: CGPoint(x: -6, y: 1.7)); p.addLine(to: CGPoint(x: -10.2, y: 0.5)); p.closeSubpath()
        }
        c.fill(glass, with: vertical([rgb(0xF4FBFF), rgb(0xBFDDF2)], from: -1.7, to: 1.7))
        // Liquid drawn up into the tube.
        c.fill(Path { p in
            p.move(to: CGPoint(x: -10, y: -0.4)); p.addLine(to: CGPoint(x: -6, y: -1.2)); p.addLine(to: CGPoint(x: -1.5, y: -1.2))
            p.addLine(to: CGPoint(x: -1.5, y: 1.2)); p.addLine(to: CGPoint(x: -6, y: 1.2)); p.addLine(to: CGPoint(x: -10, y: 0.4)); p.closeSubpath()
        }, with: .color(rgb(0x18A9C9)))
        c.stroke(glass, with: .color(outline.opacity(0.7)), lineWidth: 0.55)

        // Collar and rubber bulb.
        c.fill(Path(roundedRect: CGRect(x: 2.6, y: -2.6, width: 1.8, height: 5.2), cornerRadius: 0.5),
               with: vertical([rgb(0x9AA3AD), rgb(0x56606B)], from: -2.6, to: 2.6))
        let bulb = Path(roundedRect: CGRect(x: 4.2, y: -2.9, width: 6.6, height: 5.8), cornerRadius: 2.9)
        c.fill(bulb, with: vertical([rgb(0x5C6B7A), rgb(0x2E3A46)], from: -2.9, to: 2.9))
        c.fill(Path(roundedRect: CGRect(x: 5.4, y: -2.1, width: 4, height: 1.1), cornerRadius: 0.55), with: .color(.white.opacity(0.35)))
        c.stroke(bulb, with: .color(outline.opacity(0.8)), lineWidth: 0.55)

        // A bead of colour at the tip, drawn upright.
        context.fill(Path(ellipseIn: CGRect(x: 1.4, y: 16.6, width: 2.6, height: 2.6)), with: .color(rgb(0x18A9C9)))
    }

    // MARK: Magnifier

    /// A magnifying glass with a tinted lens and a dark handle.
    private static func drawMagnifier(in context: inout GraphicsContext) {
        // Handle first so the rim overlaps it.
        let handle = Path { $0.move(to: CGPoint(x: 12.4, y: 12.4)); $0.addLine(to: CGPoint(x: 17.6, y: 17.6)) }
        context.stroke(handle, with: .color(rgb(0x3B3F45)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        context.stroke(Path { $0.move(to: CGPoint(x: 13.6, y: 13)); $0.addLine(to: CGPoint(x: 16.8, y: 16.2)) },
                       with: .color(.white.opacity(0.25)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))

        let lens = Path(ellipseIn: CGRect(x: 2.6, y: 2.6, width: 11, height: 11))
        context.fill(lens, with: .linearGradient(Gradient(colors: [rgb(0xE6F4FF), rgb(0x8EC5F0)]),
                                                 startPoint: CGPoint(x: 4, y: 4), endPoint: CGPoint(x: 12, y: 12)))
        // Glint.
        context.stroke(Path { p in p.addArc(center: CGPoint(x: 8.1, y: 8.1), radius: 3.6, startAngle: .degrees(195), endAngle: .degrees(255), clockwise: false) },
                       with: .color(.white), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        context.stroke(lens, with: .linearGradient(Gradient(colors: [rgb(0xB9C2CC), rgb(0x5E6873)]),
                                                   startPoint: CGPoint(x: 3, y: 3), endPoint: CGPoint(x: 13, y: 13)), lineWidth: 1.6)
    }
}
