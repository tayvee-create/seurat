import CoreGraphics

/// The shapes drawn by dragging out a box, in gallery order.
public enum ShapeKind: CaseIterable, Sendable {
    case ellipse, rectangle, roundedRectangle
    case triangle, rightTriangle, diamond, pentagon, hexagon
    case rightArrow, leftArrow, upArrow, downArrow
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

    /// The rectangle in pixel-edge coordinates: from the left edge of the first
    /// pixel to the right edge of the last.
    public var edges: CGRect {
        CGRect(x: minX, y: minY, width: width, height: height)
    }
}

extension ShapeKind {
    /// Rounded rectangles use a fixed corner size regardless of the shape's size.
    static let cornerRadius = 8.0

    /// The corners of the straight-sided shapes in `r`, or nil for the curved ones.
    func vertices(in r: CGRect) -> [CGPoint]? {
        let w = r.width, h = r.height
        func at(_ fx: CGFloat, _ fy: CGFloat) -> CGPoint { CGPoint(x: r.minX + fx * w, y: r.minY + fy * h) }
        switch self {
        case .ellipse, .roundedRectangle:
            return nil
        case .rectangle:
            return [at(0, 0), at(1, 0), at(1, 1), at(0, 1)]
        case .triangle:
            return [at(0.5, 0), at(1, 1), at(0, 1)]
        case .rightTriangle:
            return [at(0, 0), at(1, 1), at(0, 1)]
        case .diamond:
            return [at(0.5, 0), at(1, 0.5), at(0.5, 1), at(0, 0.5)]
        case .pentagon:
            // A regular pentagon stretched to fill the box: point at the top, flat base.
            let top = -1.0, bottom = cos(Double.pi / 5), halfWidth = sin(2 * Double.pi / 5)
            return (0..<5).map { i in
                let angle = -Double.pi / 2 + Double(i) * 2 * Double.pi / 5
                return at(0.5 + cos(angle) / halfWidth / 2, (sin(angle) - top) / (bottom - top))
            }
        case .hexagon:
            return [at(0.25, 0), at(0.75, 0), at(1, 0.5), at(0.75, 1), at(0.25, 1), at(0, 0.5)]
        case .rightArrow:
            return Self.unitRightArrow.map { at($0.x, $0.y) }
        case .leftArrow:
            return Self.unitRightArrow.map { at(1 - $0.x, $0.y) }
        case .downArrow:
            return Self.unitRightArrow.map { at($0.y, $0.x) }
        case .upArrow:
            return Self.unitRightArrow.map { at($0.y, 1 - $0.x) }
        }
    }

    /// A right-pointing arrow in a unit square: half-height shaft, head from 55% across.
    private static let unitRightArrow: [CGPoint] = [
        CGPoint(x: 0, y: 0.25), CGPoint(x: 0.55, y: 0.25), CGPoint(x: 0.55, y: 0), CGPoint(x: 1, y: 0.5),
        CGPoint(x: 0.55, y: 1), CGPoint(x: 0.55, y: 0.75), CGPoint(x: 0, y: 0.75),
    ]

    /// The outline path for this shape in `bounds`, or nil if `bounds` is empty.
    public func path(in bounds: CGRect) -> CGPath? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        switch self {
        case .ellipse:
            return CGPath(ellipseIn: bounds, transform: nil)
        case .roundedRectangle:
            let r = min(Self.cornerRadius, bounds.width / 2, bounds.height / 2)
            return CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil)
        default:
            let path = CGMutablePath()
            path.addLines(between: vertices(in: bounds)!)
            path.closeSubpath()
            return path
        }
    }

    /// Even-odd point-in-polygon test.
    static func polygon(_ vertices: [CGPoint], contains point: CGPoint) -> Bool {
        var inside = false
        var j = vertices.count - 1
        for i in vertices.indices {
            let a = vertices[i], b = vertices[j]
            if (a.y > point.y) != (b.y > point.y),
               point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

/// Answers "is this pixel's centre inside the shape?" for one shape in one box,
/// with the box edges and polygon corners worked out once up front.
struct ShapeTester {
    private let kind: ShapeKind
    private let rect: PixelRect
    private let left, right, top, bottom: Double
    private let cornerRadius: Double
    private let vertices: [CGPoint]?

    init(_ kind: ShapeKind, in rect: PixelRect) {
        self.kind = kind
        self.rect = rect
        left = Double(rect.minX); right = Double(rect.maxX + 1)
        top = Double(rect.minY); bottom = Double(rect.maxY + 1)
        cornerRadius = min(ShapeKind.cornerRadius, (right - left) / 2, (bottom - top) / 2)
        vertices = kind == .rectangle ? nil : kind.vertices(in: rect.edges)
    }

    func contains(x: Int, y: Int) -> Bool {
        guard x >= rect.minX, x <= rect.maxX, y >= rect.minY, y <= rect.maxY else { return false }
        let px = Double(x) + 0.5, py = Double(y) + 0.5
        switch kind {
        case .rectangle:
            return true
        case .ellipse:
            let rx = (right - left) / 2, ry = (bottom - top) / 2
            let dx = (px - (left + rx)) / rx, dy = (py - (top + ry)) / ry
            return dx * dx + dy * dy <= 1
        case .roundedRectangle:
            // Distance from the pixel to the inner rectangle the corners are centred on.
            let r = cornerRadius
            let dx = max(left + r - px, 0, px - (right - r))
            let dy = max(top + r - py, 0, py - (bottom - r))
            return dx * dx + dy * dy <= r * r
        default:
            return ShapeKind.polygon(vertices!, contains: CGPoint(x: px, y: py))
        }
    }
}

extension Bitmap {
    /// Draws a shape in `rect`. Thick outlines grow inwards so the shape never spills
    /// outside the dragged rectangle. Pass nil to skip outline or fill.
    public mutating func drawShape(_ kind: ShapeKind, in rect: PixelRect, outline: Color32?, fill: Color32?, lineWidth: Int = 1) {
        let w = max(lineWidth, 1)
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width - 1)
        let y0 = max(rect.minY, 0), y1 = min(rect.maxY, height - 1)
        guard x0 <= x1, y0 <= y1 else { return }

        // Test every pixel once, over the visible part of the box plus a line-width
        // margin, so the outline check below is just lookups.
        let tester = ShapeTester(kind, in: rect)
        let mx0 = max(x0 - w, rect.minX), mx1 = min(x1 + w, rect.maxX)
        let my0 = max(y0 - w, rect.minY), my1 = min(y1 + w, rect.maxY)
        let maskWidth = mx1 - mx0 + 1
        var mask = [Bool](repeating: false, count: maskWidth * (my1 - my0 + 1))
        for y in my0...my1 {
            for x in mx0...mx1 {
                mask[(y - my0) * maskWidth + x - mx0] = tester.contains(x: x, y: y)
            }
        }
        func inside(_ x: Int, _ y: Int) -> Bool {
            x >= mx0 && x <= mx1 && y >= my0 && y <= my1 && mask[(y - my0) * maskWidth + x - mx0]
        }

        for y in y0...y1 {
            for x in x0...x1 where inside(x, y) {
                // Interior if the pixels a line-width away in all four directions are
                // inside too. This gives an outline `w` thick that is always closed,
                // even on very flat ellipses and pointed arrows.
                let isInterior = inside(x - w, y) && inside(x + w, y) && inside(x, y - w) && inside(x, y + w)
                if let color = isInterior ? fill : (outline ?? fill) {
                    pixels[y * width + x] = color.argb
                }
            }
        }
    }
}
