/// The closed shapes from the bottom of the tool box.
public enum ShapeKind: Sendable {
    case rectangle, ellipse, roundedRectangle
}

/// Paint’s three fill options for shapes. Colours are for a left-drag; a right-drag
/// swaps foreground and background.
public enum FillMode: CaseIterable, Sendable {
    /// Foreground outline, nothing inside.
    case outline
    /// Foreground outline, filled with the background colour.
    case outlineAndFill
    /// Solid foreground, no separate outline.
    case fill
}

/// A rectangle of whole pixels; both corners are included.
public struct PixelRect: Equatable, Sendable {
    public var minX: Int, minY: Int, maxX: Int, maxY: Int

    /// The rectangle spanned by two corner points, in any order.
    public init(_ a: PixelPoint, _ b: PixelPoint) {
        minX = min(a.x, b.x); maxX = max(a.x, b.x)
        minY = min(a.y, b.y); maxY = max(a.y, b.y)
    }

    public var width: Int { maxX - minX + 1 }
    public var height: Int { maxY - minY + 1 }
}

extension ShapeKind {
    /// Paint's rounded rectangles use a fixed corner size regardless of the shape's size.
    static let cornerRadius = 8.0

    /// Whether the centre of pixel (x, y) lies inside this shape drawn in `rect`.
    func contains(x: Int, y: Int, in rect: PixelRect) -> Bool {
        guard x >= rect.minX, x <= rect.maxX, y >= rect.minY, y <= rect.maxY else { return false }
        let px = Double(x) + 0.5, py = Double(y) + 0.5
        let left = Double(rect.minX), right = Double(rect.maxX + 1)
        let top = Double(rect.minY), bottom = Double(rect.maxY + 1)
        switch self {
        case .rectangle:
            return true
        case .ellipse:
            let rx = (right - left) / 2, ry = (bottom - top) / 2
            let dx = (px - (left + rx)) / rx, dy = (py - (top + ry)) / ry
            return dx * dx + dy * dy <= 1
        case .roundedRectangle:
            let r = min(Self.cornerRadius, (right - left) / 2, (bottom - top) / 2)
            // Distance from the pixel to the inner rectangle the corners are centred on.
            let dx = max(left + r - px, 0, px - (right - r))
            let dy = max(top + r - py, 0, py - (bottom - r))
            return dx * dx + dy * dy <= r * r
        }
    }
}

extension Bitmap {
    /// Draws a shape in `rect`. Thick outlines grow inwards so the shape never spills
    /// outside the dragged rectangle, as in Paint. Pass nil to skip outline or fill.
    public mutating func drawShape(_ kind: ShapeKind, in rect: PixelRect, outline: Color32?, fill: Color32?, lineWidth: Int = 1) {
        let w = max(lineWidth, 1)
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width - 1)
        let y0 = max(rect.minY, 0), y1 = min(rect.maxY, height - 1)
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            for x in x0...x1 where kind.contains(x: x, y: y, in: rect) {
                // Interior if the pixels a line-width away in all four directions are
                // inside too. The shapes are convex, so this gives an outline exactly
                // `w` thick that is always closed, even on very flat ellipses.
                let isInterior = kind.contains(x: x - w, y: y, in: rect) && kind.contains(x: x + w, y: y, in: rect)
                    && kind.contains(x: x, y: y - w, in: rect) && kind.contains(x: x, y: y + w, in: rect)
                if let color = isInterior ? fill : (outline ?? fill) {
                    pixels[y * width + x] = color.argb
                }
            }
        }
    }
}
