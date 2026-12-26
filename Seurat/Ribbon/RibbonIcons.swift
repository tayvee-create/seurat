import SwiftUI

/// Colourful hand-drawn ribbon icons, drawn on a 20 × 20 grid and scaled to
/// whatever size they're shown at (20 pt for small buttons, 32 pt for large ones).
struct RibbonIcon: View {
    enum Kind {
        // Tools
        case pencil, fill, text, eraser, colorPicker, magnifier, clone
        // Clipboard and Image
        case paste, cut, copy, select, crop, resize, rotate
        // Brushes, Shapes and Colours
        case brushes, outline, shapeFill, editColors
        // View
        case zoomIn, zoomOut, actualSize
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
            case .clone: Self.drawStamp(in: &context)
            case .paste: Self.drawClipboard(in: &context)
            case .cut: Self.drawScissors(in: &context)
            case .copy: Self.drawPages(in: &context)
            case .select: Self.drawSelection(in: &context)
            case .crop: Self.drawCropMarks(in: &context)
            case .resize: Self.drawResize(in: &context)
            case .rotate: Self.drawRotate(in: &context)
            case .brushes: Self.drawBrush(in: &context)
            case .outline: Self.drawOutlineOption(in: &context)
            case .shapeFill: Self.drawFillOption(in: &context)
            case .editColors: Self.drawPalette(in: &context)
            case .zoomIn: Self.drawZoom(in: &context, symbol: "+")
            case .zoomOut: Self.drawZoom(in: &context, symbol: "−")
            case .actualSize: Self.drawZoom(in: &context, symbol: "1:1")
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

    // MARK: Clone

    /// A rubber stamp with a wooden handle, over the line it has printed.
    private static func drawStamp(in context: inout GraphicsContext) {
        let edge = GraphicsContext.Shading.color(outline.opacity(0.7))
        let handle = Path {
            $0.move(to: CGPoint(x: 8.6, y: 11))
            $0.addCurve(to: CGPoint(x: 7, y: 4.6), control1: CGPoint(x: 9.2, y: 8.4), control2: CGPoint(x: 7, y: 7))
            $0.addCurve(to: CGPoint(x: 13, y: 4.6), control1: CGPoint(x: 7, y: 0.6), control2: CGPoint(x: 13, y: 0.6))
            $0.addCurve(to: CGPoint(x: 11.4, y: 11), control1: CGPoint(x: 13, y: 7), control2: CGPoint(x: 10.8, y: 8.4))
            $0.closeSubpath()
        }
        context.fill(handle, with: vertical([rgb(0xE9B777), rgb(0xB9783A)], from: 1.5, to: 11))
        context.stroke(handle, with: edge, lineWidth: 0.6)
        let base = Path(roundedRect: CGRect(x: 3.4, y: 10.6, width: 13.2, height: 4.4), cornerRadius: 1.3)
        context.fill(base, with: vertical([rgb(0x7DB4F0), rgb(0x2F6FC4)], from: 10.6, to: 15))
        context.stroke(base, with: edge, lineWidth: 0.6)
        context.fill(Path(roundedRect: CGRect(x: 3.4, y: 16.7, width: 13.2, height: 1.5), cornerRadius: 0.7),
                     with: .color(rgb(0x2F6FC4)))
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

// MARK: - Clipboard, Image, Brushes, Colours and View icons

extension RibbonIcon {
    private static func line(_ a: CGPoint, _ b: CGPoint) -> Path {
        Path { $0.move(to: a); $0.addLine(to: b) }
    }

    /// A filled arrowhead with its point at `tip`, pointing along `direction`.
    private static func arrowHead(at tip: CGPoint, direction: CGVector, length: CGFloat = 2.6, halfWidth: CGFloat = 1.8) -> Path {
        let len = max(hypot(direction.dx, direction.dy), 0.001)
        let d = CGVector(dx: direction.dx / len, dy: direction.dy / len)
        let base = CGPoint(x: tip.x - d.dx * length, y: tip.y - d.dy * length)
        return Path { p in
            p.move(to: tip)
            p.addLine(to: CGPoint(x: base.x - d.dy * halfWidth, y: base.y + d.dx * halfWidth))
            p.addLine(to: CGPoint(x: base.x + d.dy * halfWidth, y: base.y - d.dx * halfWidth))
            p.closeSubpath()
        }
    }

    /// A sheet of paper with ruled lines.
    private static func drawSheet(_ rect: CGRect, in context: inout GraphicsContext, fill: Color = .white) {
        let sheet = Path(rect)
        context.fill(sheet, with: .color(fill))
        var y = rect.minY + 2.6
        while y < rect.maxY - 1.2 {
            context.stroke(line(CGPoint(x: rect.minX + 1.4, y: y), CGPoint(x: rect.maxX - 1.4, y: y)),
                           with: .color(rgb(0x8DB8E6)), lineWidth: 0.7)
            y += 2
        }
        context.stroke(sheet, with: .color(outline.opacity(0.7)), lineWidth: 0.6)
    }

    // MARK: Paste

    /// A clipboard holding a sheet of paper.
    fileprivate static func drawClipboard(in context: inout GraphicsContext) {
        let board = Path(roundedRect: CGRect(x: 3, y: 2.6, width: 14, height: 16.4), cornerRadius: 1.6)
        context.fill(board, with: vertical([rgb(0xD69A5C), rgb(0xA8692F)], from: 2.6, to: 19))
        context.stroke(board, with: .color(outline.opacity(0.75)), lineWidth: 0.6)
        drawSheet(CGRect(x: 5, y: 5.4, width: 10, height: 11.8), in: &context)
        let clip = Path(roundedRect: CGRect(x: 6.6, y: 1, width: 6.8, height: 3.6), cornerRadius: 1.1)
        context.fill(clip, with: vertical([rgb(0xF2F4F7), rgb(0x9DA6B0)], from: 1, to: 4.6))
        context.stroke(clip, with: .color(outline.opacity(0.75)), lineWidth: 0.6)
        context.fill(Path(roundedRect: CGRect(x: 8.6, y: 1.7, width: 2.8, height: 1), cornerRadius: 0.5), with: .color(rgb(0x5E6873)))
    }

    // MARK: Cut

    /// Open scissors, blades up, with blue handles.
    fileprivate static func drawScissors(in context: inout GraphicsContext) {
        let pivot = CGPoint(x: 10, y: 9.4)
        // Each half runs from a handle ring through the pivot to a blade tip.
        for (ring, tip) in [(CGPoint(x: 13.9, y: 15.2), CGPoint(x: 4.6, y: 1.4)), (CGPoint(x: 6.1, y: 15.2), CGPoint(x: 15.4, y: 1.4))] {
            let dx = tip.x - pivot.x, dy = tip.y - pivot.y, len = hypot(dx, dy)
            let n = CGVector(dx: -dy / len * 1.25, dy: dx / len * 1.25)
            let blade = Path { p in
                p.move(to: tip)
                p.addLine(to: CGPoint(x: pivot.x + n.dx, y: pivot.y + n.dy))
                p.addLine(to: CGPoint(x: pivot.x - n.dx * 0.6, y: pivot.y - n.dy * 0.6))
                p.closeSubpath()
            }
            context.fill(blade, with: .linearGradient(Gradient(colors: [rgb(0xF4F6F8), rgb(0xA9B2BC)]), startPoint: tip, endPoint: pivot))
            context.stroke(blade, with: .color(outline.opacity(0.75)), lineWidth: 0.55)
            context.stroke(line(pivot, ring), with: .color(rgb(0x2467C8)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            let ringPath = Path(ellipseIn: CGRect(x: ring.x - 2.9, y: ring.y - 2.9, width: 5.8, height: 5.8))
            context.stroke(ringPath, with: .color(rgb(0x2F7DE1)), lineWidth: 1.7)
        }
        context.fill(Path(ellipseIn: CGRect(x: pivot.x - 0.9, y: pivot.y - 0.9, width: 1.8, height: 1.8)), with: .color(rgb(0x4A525B)))
    }

    // MARK: Copy

    /// Two overlapping pages.
    fileprivate static func drawPages(in context: inout GraphicsContext) {
        drawSheet(CGRect(x: 2.5, y: 1.8, width: 10, height: 12.6), in: &context, fill: rgb(0xEEF1F5))
        drawSheet(CGRect(x: 7.5, y: 5.6, width: 10, height: 12.6), in: &context)
    }

    // MARK: Select

    /// A dashed selection box with a pointer.
    fileprivate static func drawSelection(in context: inout GraphicsContext) {
        let box = Path(CGRect(x: 2.2, y: 3.2, width: 14.6, height: 11.6))
        context.fill(box, with: .color(rgb(0x9CC6F2).opacity(0.3)))
        // Black dashes over white "marching ants" show up on light and dark ribbons.
        context.stroke(box, with: .color(.white), lineWidth: 1)
        context.stroke(box, with: .color(rgb(0x2B2B2B)), style: StrokeStyle(lineWidth: 1, dash: [1.6, 1.2]))
        let pointer = Path { p in
            p.move(to: CGPoint(x: 12.4, y: 10.4)); p.addLine(to: CGPoint(x: 12.4, y: 19))
            p.addLine(to: CGPoint(x: 14.4, y: 17)); p.addLine(to: CGPoint(x: 15.8, y: 19.6))
            p.addLine(to: CGPoint(x: 17, y: 19)); p.addLine(to: CGPoint(x: 15.6, y: 16.4))
            p.addLine(to: CGPoint(x: 18.4, y: 16.4)); p.closeSubpath()
        }
        context.fill(pointer, with: .color(.white))
        context.stroke(pointer, with: .color(rgb(0x1F1F1F)), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round))
    }

    // MARK: Crop

    /// Two crop corners, one blue.
    fileprivate static func drawCropMarks(in context: inout GraphicsContext) {
        let style = StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter)
        context.stroke(Path { p in
            p.move(to: CGPoint(x: 6, y: 2)); p.addLine(to: CGPoint(x: 6, y: 14)); p.addLine(to: CGPoint(x: 18, y: 14))
        }, with: .color(rgb(0x8A939C)), style: style)
        context.stroke(Path { p in
            p.move(to: CGPoint(x: 2, y: 6)); p.addLine(to: CGPoint(x: 14, y: 6)); p.addLine(to: CGPoint(x: 14, y: 18))
        }, with: .color(rgb(0x2F7DE1)), style: style)
    }

    // MARK: Resize

    /// A small picture growing into a larger frame.
    fileprivate static func drawResize(in context: inout GraphicsContext) {
        context.stroke(Path(CGRect(x: 2.5, y: 2.5, width: 15, height: 15)), with: .color(rgb(0x7A838C)),
                       style: StrokeStyle(lineWidth: 0.9, dash: [1.5, 1]))
        let small = Path(CGRect(x: 2.5, y: 10.5, width: 7, height: 7))
        context.fill(small, with: vertical([rgb(0xBFE0FF), rgb(0x6FA8E8)], from: 10.5, to: 17.5))
        context.stroke(small, with: .color(rgb(0x1F5FB8)), lineWidth: 0.9)
        context.stroke(line(CGPoint(x: 8, y: 12), CGPoint(x: 14.6, y: 5.4)), with: .color(rgb(0x2F7DE1)),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        context.fill(arrowHead(at: CGPoint(x: 16, y: 4), direction: CGVector(dx: 1, dy: -1)), with: .color(rgb(0x2F7DE1)))
    }

    // MARK: Rotate

    /// A landscape picture with a curved arrow turning it.
    fileprivate static func drawRotate(in context: inout GraphicsContext) {
        let card = CGRect(x: 1.8, y: 7.2, width: 12.4, height: 10.4)
        let frame = Path(card)
        context.fill(frame, with: vertical([rgb(0x8FCBFF), rgb(0xDDF0FF)], from: card.minY, to: card.maxY))
        var inside = context
        inside.clip(to: frame)
        inside.fill(Path(ellipseIn: CGRect(x: -1, y: 12.6, width: 11, height: 9)), with: .color(rgb(0x4CAF50)))
        inside.fill(Path(ellipseIn: CGRect(x: 6, y: 13.4, width: 11, height: 9)), with: .color(rgb(0x2E8B3E)))
        inside.fill(Path(ellipseIn: CGRect(x: 9.6, y: 8.6, width: 2.6, height: 2.6)), with: .color(rgb(0xFFC926)))
        context.stroke(frame, with: .color(outline.opacity(0.75)), lineWidth: 0.6)

        // Clockwise arrow over the top right.
        let centre = CGPoint(x: 12.4, y: 8.6), radius: CGFloat = 5.6
        let end = Angle.degrees(10)
        context.stroke(Path { p in p.addArc(center: centre, radius: radius, startAngle: .degrees(-155), endAngle: end, clockwise: false) },
                       with: .color(rgb(0xF28C28)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        let tip = CGPoint(x: centre.x + radius * cos(end.radians), y: centre.y + radius * sin(end.radians))
        context.fill(arrowHead(at: CGPoint(x: tip.x - 0.4, y: tip.y + 1.6), direction: CGVector(dx: -sin(end.radians), dy: cos(end.radians)),
                               length: 3, halfWidth: 2.1),
                     with: .color(rgb(0xF28C28)))
    }

    // MARK: Brushes

    /// A paintbrush with orange paint on its bristles and a stroke beneath.
    fileprivate static func drawBrush(in context: inout GraphicsContext) {
        // The stroke it has just painted.
        context.stroke(Path { p in
            p.move(to: CGPoint(x: 1.6, y: 18.2))
            p.addQuadCurve(to: CGPoint(x: 9, y: 17.4), control: CGPoint(x: 5, y: 15.6))
        }, with: .color(rgb(0xF28C28)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

        var c = context
        lyingDiagonally(&c, degrees: -45, offset: CGPoint(x: 10.8, y: 9.2))
        // Handle, tapering to a rounded end.
        let handle = Path { p in
            p.move(to: CGPoint(x: 0, y: -1.7)); p.addLine(to: CGPoint(x: 9, y: -1.1))
            p.addQuadCurve(to: CGPoint(x: 9, y: 1.1), control: CGPoint(x: 10.4, y: 0))
            p.addLine(to: CGPoint(x: 0, y: 1.7)); p.closeSubpath()
        }
        c.fill(handle, with: vertical([rgb(0xE07A5F), rgb(0xA63A24)], from: -1.7, to: 1.7))
        c.stroke(handle, with: .color(outline.opacity(0.7)), lineWidth: 0.55)
        // Metal ferrule.
        let ferrule = Path(CGRect(x: -3.8, y: -2.1, width: 3.8, height: 4.2))
        c.fill(ferrule, with: vertical([rgb(0xF2F2F2), rgb(0xA8A8A8), rgb(0x8A8A8A)], from: -2.1, to: 2.1))
        c.stroke(ferrule, with: .color(outline.opacity(0.7)), lineWidth: 0.55)
        // Bristles dipped in paint.
        let bristles = Path { p in
            p.move(to: CGPoint(x: -3.8, y: -2.2))
            p.addQuadCurve(to: CGPoint(x: -10.4, y: 0), control: CGPoint(x: -8.6, y: -2.6))
            p.addQuadCurve(to: CGPoint(x: -3.8, y: 2.2), control: CGPoint(x: -8.6, y: 2.6))
            p.closeSubpath()
        }
        c.fill(bristles, with: .linearGradient(Gradient(colors: [rgb(0xE9D3A8), rgb(0xF7A440), rgb(0xE0601B)]),
                                               startPoint: CGPoint(x: -3.8, y: 0), endPoint: CGPoint(x: -10.4, y: 0)))
        c.stroke(bristles, with: .color(outline.opacity(0.7)), lineWidth: 0.55)
    }

    // MARK: Outline and Fill options

    /// A shape outline with a small pencil tracing it.
    fileprivate static func drawOutlineOption(in context: inout GraphicsContext) {
        context.stroke(Path(roundedRect: CGRect(x: 2, y: 2, width: 12.5, height: 12.5), cornerRadius: 1),
                       with: .color(rgb(0x2F7DE1)), lineWidth: 1.6)
        var small = context
        small.translateBy(x: 7.6, y: 7.6)
        small.scaleBy(x: 0.62, y: 0.62)
        drawPencil(in: &small)
    }

    /// A filled shape with a small paint bucket.
    fileprivate static func drawFillOption(in context: inout GraphicsContext) {
        let shape = Path(roundedRect: CGRect(x: 2, y: 2, width: 12.5, height: 12.5), cornerRadius: 1)
        context.fill(shape, with: vertical([rgb(0x9FD0FF), rgb(0x4A97E8)], from: 2, to: 14.5))
        context.stroke(shape, with: .color(rgb(0x1F5FB8)), lineWidth: 0.8)
        var small = context
        small.translateBy(x: 7.4, y: 7.4)
        small.scaleBy(x: 0.64, y: 0.64)
        drawBucket(in: &small)
    }

    // MARK: Edit colours

    /// An artist's palette with dabs of paint.
    fileprivate static func drawPalette(in context: inout GraphicsContext) {
        context.drawLayer { layer in
            let board = Path { p in
                p.move(to: CGPoint(x: 10.4, y: 2))
                p.addCurve(to: CGPoint(x: 18.6, y: 10.6), control1: CGPoint(x: 15.6, y: 2), control2: CGPoint(x: 18.8, y: 5.6))
                p.addCurve(to: CGPoint(x: 12.4, y: 15.2), control1: CGPoint(x: 18.4, y: 14), control2: CGPoint(x: 15, y: 13.4))
                p.addCurve(to: CGPoint(x: 9.6, y: 18.4), control1: CGPoint(x: 10.6, y: 16.4), control2: CGPoint(x: 12.2, y: 18.4))
                p.addCurve(to: CGPoint(x: 1.4, y: 10.2), control1: CGPoint(x: 4.6, y: 18.4), control2: CGPoint(x: 1.4, y: 14.8))
                p.addCurve(to: CGPoint(x: 10.4, y: 2), control1: CGPoint(x: 1.4, y: 5.4), control2: CGPoint(x: 5.4, y: 2))
            }
            layer.fill(board, with: .linearGradient(Gradient(colors: [rgb(0xF3D6A4), rgb(0xD9A866)]),
                                                    startPoint: CGPoint(x: 4, y: 3), endPoint: CGPoint(x: 16, y: 18)))
            layer.stroke(board, with: .color(outline.opacity(0.7)), lineWidth: 0.6)
            // Thumb hole, cut right through.
            layer.blendMode = .destinationOut
            layer.fill(Path(ellipseIn: CGRect(x: 12.6, y: 9.6, width: 3.2, height: 2.6)), with: .color(.black))
            layer.blendMode = .normal
            layer.stroke(Path(ellipseIn: CGRect(x: 12.6, y: 9.6, width: 3.2, height: 2.6)), with: .color(outline.opacity(0.5)), lineWidth: 0.5)
            for (x, y, hex) in [(5.0, 6.6, UInt32(0xE53935)), (9.4, 4.6, 0xFFC926), (4.2, 11.4, 0x2F7DE1), (7.4, 14.6, 0x43A047), (14.2, 6.2, 0x8E44AD)] {
                layer.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: .color(rgb(hex)))
            }
        }
    }

    // MARK: Zoom

    /// The magnifier with a symbol in its lens.
    fileprivate static func drawZoom(in context: inout GraphicsContext, symbol: String) {
        drawMagnifier(in: &context)
        let size: CGFloat = symbol.count > 1 ? 4.6 : 9
        let mark = Text(symbol).font(.system(size: size, weight: .heavy)).foregroundColor(rgb(0x1E4FA3))
        context.draw(mark, at: CGPoint(x: 8.1, y: 8.0), anchor: .center)
    }
}
