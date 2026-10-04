import CoreGraphics

/// Anti-aliased drawing for the brush, lines and shapes, rendered by Core Graphics
/// straight into the bitmap's pixels. Geometry matches the pixel-sharp versions:
/// points are pixel centres, and shapes stay inside the dragged rectangle.
extension Bitmap {
    /// A brush stroke or line through the centres of `points`, with round ends and joins.
    public mutating func drawSmoothPath(through points: [PixelPoint], color: Color32, width: Int) {
        guard let first = points.first else { return }
        withGraphicsContext { context in
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(CGFloat(max(width, 1)))
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.move(to: first.centre)
            // A single tap still needs a segment for the round caps to draw a dot.
            for point in points.count == 1 ? points : Array(points.dropFirst()) {
                context.addLine(to: point.centre)
            }
            context.strokePath()
        }
    }

    /// A shape in `rect` with an anti-aliased outline drawn inside its edge, and/or a fill.
    public mutating func drawSmoothShape(_ kind: ShapeKind, in rect: PixelRect, outline: Color32?, fill: Color32?, lineWidth: Int = 1) {
        let bounds = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
        let w = CGFloat(max(lineWidth, 1))
        withGraphicsContext { context in
            if let fill {
                // With an outline, fill only up to the middle of the outline so the
                // fill's soft edge is hidden under it.
                let fillBounds = outline == nil ? bounds : bounds.insetBy(dx: w / 2, dy: w / 2)
                if let path = kind.path(in: fillBounds) {
                    context.setFillColor(fill.cgColor)
                    context.addPath(path)
                    context.fillPath()
                }
            }
            if let outline, let path = kind.path(in: bounds.insetBy(dx: w / 2, dy: w / 2)) {
                context.setStrokeColor(outline.cgColor)
                context.setLineWidth(w)
                context.addPath(path)
                context.strokePath()
            } else if let outline, fill == nil {
                // Too small to have an inside: the whole shape is outline.
                context.setFillColor(outline.cgColor)
                context.fill(bounds)
            }
        }
    }

    /// Runs `body` with a Core Graphics context over the pixels, y pointing down.
    private mutating func withGraphicsContext(_ body: (CGContext) -> Void) {
        let width = width, height = height
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: Self.colorSpace, bitmapInfo: Self.bitmapInfo) else { return }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.setShouldAntialias(true)
            body(context)
        }
    }
}

extension PixelPoint {
    var centre: CGPoint {
        CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)
    }
}

extension ShapeKind {
    /// The outline path for this shape in `bounds`, or nil if `bounds` is empty.
    func path(in bounds: CGRect) -> CGPath? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        switch self {
        case .rectangle:
            return CGPath(rect: bounds, transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: bounds, transform: nil)
        case .roundedRectangle:
            let r = min(Self.cornerRadius, bounds.width / 2, bounds.height / 2)
            return CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil)
        }
    }
}
