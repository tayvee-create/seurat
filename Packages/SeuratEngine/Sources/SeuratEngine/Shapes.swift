import CoreGraphics

/// The shapes drawn by dragging out a box, in gallery order.
public enum ShapeKind: CaseIterable, Sendable {
    case ellipse, rectangle, roundedRectangle
    case triangle, rightTriangle, diamond, pentagon, hexagon
    case rightArrow, leftArrow, upArrow, downArrow
    case fourPointStar, fivePointStar, sixPointStar
    case roundedCallout, ovalCallout
    case heart, lightning

    /// Speech bubbles have a tail, so which way they're dragged matters: the tail
    /// is at the bottom left, or swaps side when the shape is dragged leftwards or
    /// upwards. Every other shape looks the same however it's dragged.
    var hasTail: Bool { self == .roundedCallout || self == .ovalCallout }
}

/// Which way round a shape with a tail is drawn.
public struct ShapeMirror: Equatable, Sendable {
    public var x = false, y = false

    public init(x: Bool = false, y: Bool = false) {
        self.x = x
        self.y = y
    }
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
        case .ellipse, .roundedRectangle, .roundedCallout, .ovalCallout, .heart:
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
        case .fourPointStar:
            return Self.unitStar(points: 4, inner: 0.38).map { at($0.x, $0.y) }
        case .fivePointStar:
            // The inner corners of a five-pointed star drawn with straight lines.
            return Self.unitStar(points: 5, inner: 0.382).map { at($0.x, $0.y) }
        case .sixPointStar:
            return Self.unitStar(points: 6, inner: 0.577).map { at($0.x, $0.y) }
        case .lightning:
            return [at(0.39, 0), at(0.6, 0.28), at(0.52, 0.32), at(0.77, 0.56), at(0.69, 0.6), at(1, 1),
                    at(0.46, 0.7), at(0.56, 0.64), at(0.23, 0.45), at(0.35, 0.38), at(0, 0.18)]
        }
    }

    /// A star, one point up, stretched to fill a unit square. `inner` is how far out
    /// the inner corners are, as a share of the points' distance.
    private static func unitStar(points count: Int, inner: Double) -> [CGPoint] {
        let corners = (0..<count * 2).map { i in
            let angle = -Double.pi / 2 + Double(i) * .pi / Double(count), radius = i.isMultiple(of: 2) ? 1 : inner
            return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
        }
        let minX = corners.map(\.x).min()!, maxX = corners.map(\.x).max()!
        let minY = corners.map(\.y).min()!, maxY = corners.map(\.y).max()!
        return corners.map { CGPoint(x: ($0.x - minX) / (maxX - minX), y: ($0.y - minY) / (maxY - minY)) }
    }

    /// A right-pointing arrow in a unit square: half-height shaft, head from 55% across.
    private static let unitRightArrow: [CGPoint] = [
        CGPoint(x: 0, y: 0.25), CGPoint(x: 0.55, y: 0.25), CGPoint(x: 0.55, y: 0), CGPoint(x: 1, y: 0.5),
        CGPoint(x: 0.55, y: 1), CGPoint(x: 0.55, y: 0.75), CGPoint(x: 0, y: 0.75),
    ]

    /// The outline path for this shape in `bounds`, or nil if `bounds` is empty.
    /// `mirror` only affects shapes with a tail.
    public func path(in bounds: CGRect, mirror: ShapeMirror = ShapeMirror()) -> CGPath? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        if hasTail, mirror.x || mirror.y {
            var flip = CGAffineTransform(translationX: mirror.x ? bounds.minX + bounds.maxX : 0,
                                         y: mirror.y ? bounds.minY + bounds.maxY : 0)
                .scaledBy(x: mirror.x ? -1 : 1, y: mirror.y ? -1 : 1)
            return path(in: bounds)?.copy(using: &flip)
        }
        switch self {
        case .ellipse:
            return CGPath(ellipseIn: bounds, transform: nil)
        case .roundedRectangle:
            let r = min(Self.cornerRadius, bounds.width / 2, bounds.height / 2)
            return CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil)
        case .roundedCallout: return Self.roundedCallout(in: bounds)
        case .ovalCallout: return Self.ovalCallout(in: bounds)
        case .heart: return Self.heart(in: bounds)
        default:
            let path = CGMutablePath()
            path.addLines(between: vertices(in: bounds)!)
            path.closeSubpath()
            return path
        }
    }

    /// How much of a speech bubble's height is the bubble; the rest is its tail.
    private static let bubbleShare = 0.78

    /// A rounded rectangle with a tail from its bottom edge to the bottom left.
    private static func roundedCallout(in b: CGRect) -> CGPath {
        let bottom = b.minY + b.height * bubbleShare
        let r = min(cornerRadius * 1.5, b.width / 4, (bottom - b.minY) / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: b.minX + r, y: b.minY))
        path.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: bottom), radius: r)
        path.addArc(tangent1End: CGPoint(x: b.maxX, y: bottom), tangent2End: CGPoint(x: b.minX, y: bottom), radius: r)
        path.addLine(to: CGPoint(x: b.minX + b.width * 0.45, y: bottom))
        path.addLine(to: CGPoint(x: b.minX + b.width * 0.16, y: b.maxY))
        path.addLine(to: CGPoint(x: b.minX + b.width * 0.25, y: bottom))
        path.addArc(tangent1End: CGPoint(x: b.minX, y: bottom), tangent2End: CGPoint(x: b.minX, y: b.minY), radius: r)
        path.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: r)
        path.closeSubpath()
        return path
    }

    /// An oval with a tail to the bottom left.
    private static func ovalCallout(in b: CGRect) -> CGPath {
        // Drawn as a circle and stretched, so the tail meets the oval exactly.
        let bubble = b.height * bubbleShare
        let stretch = CGAffineTransform(translationX: b.midX, y: b.minY + bubble / 2).scaledBy(x: b.width / 2, y: bubble / 2)
        let path = CGMutablePath()
        let from = 128.0 * .pi / 180, to = 100.0 * .pi / 180
        path.addArc(center: .zero, radius: 1, startAngle: from, endAngle: to + 2 * .pi, clockwise: false, transform: stretch)
        path.addLine(to: CGPoint(x: b.minX + b.width * 0.16, y: b.maxY))
        path.closeSubpath()
        return path
    }

    /// A heart, its lobes and point touching the sides of the box.
    private static func heart(in b: CGRect) -> CGPath {
        func at(_ fx: Double, _ fy: Double) -> CGPoint { CGPoint(x: b.minX + fx * b.width, y: b.minY + fy * b.height) }
        let path = CGMutablePath()
        path.move(to: at(0.5, 0.2))
        path.addCurve(to: at(0.26, 0), control1: at(0.46, 0.08), control2: at(0.37, 0))
        path.addCurve(to: at(0, 0.29), control1: at(0.11, 0), control2: at(0, 0.12))
        path.addCurve(to: at(0.5, 1), control1: at(0, 0.56), control2: at(0.27, 0.74))
        path.addCurve(to: at(1, 0.29), control1: at(0.73, 0.74), control2: at(1, 0.56))
        path.addCurve(to: at(0.74, 0), control1: at(1, 0.12), control2: at(0.89, 0))
        path.addCurve(to: at(0.5, 0.2), control1: at(0.63, 0), control2: at(0.54, 0.08))
        path.closeSubpath()
        return path
    }

    /// A curved outline as many short straight sides, for pixel-sharp drawing.
    static func corners(of path: CGPath) -> [CGPoint] {
        var corners: [CGPoint] = []
        path.flattened(threshold: 0.1).applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: corners.append(element.pointee.points[0])
            default: break
            }
        }
        return corners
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

    init(_ kind: ShapeKind, in rect: PixelRect, mirror: ShapeMirror = ShapeMirror()) {
        self.kind = kind
        self.rect = rect
        left = Double(rect.minX); right = Double(rect.maxX + 1)
        top = Double(rect.minY); bottom = Double(rect.maxY + 1)
        cornerRadius = min(ShapeKind.cornerRadius, (right - left) / 2, (bottom - top) / 2)
        switch kind {
        case .rectangle, .ellipse, .roundedRectangle: vertices = nil
        default: vertices = kind.vertices(in: rect.edges) ?? kind.path(in: rect.edges, mirror: mirror).map(ShapeKind.corners)
        }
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
    public mutating func drawShape(_ kind: ShapeKind, in rect: PixelRect, outline: Color32?, fill: Color32?, lineWidth: Int = 1,
                                   mirror: ShapeMirror = ShapeMirror()) {
        let w = max(lineWidth, 1)
        let x0 = max(rect.minX, 0), x1 = min(rect.maxX, width - 1)
        let y0 = max(rect.minY, 0), y1 = min(rect.maxY, height - 1)
        guard x0 <= x1, y0 <= y1 else { return }

        // Test every pixel once, over the visible part of the box plus a line-width
        // margin, so the outline check below is just lookups.
        let tester = ShapeTester(kind, in: rect, mirror: mirror)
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
                // Interior if every pixel up to a line-width away in all four
                // directions is inside too. This gives an outline `w` thick that is
                // always closed, even on very flat ellipses and pointed arrows. Just
                // the furthest pixel wouldn't do: it can be past a notch, such as
                // the one beside a speech bubble's tail.
                var isInterior = true, d = 1
                while isInterior, d <= w {
                    isInterior = inside(x - d, y) && inside(x + d, y) && inside(x, y - d) && inside(x, y + d)
                    d += 1
                }
                if let color = isInterior ? fill : (outline ?? fill) {
                    pixels[y * width + x] = color.argb
                }
            }
        }
    }
}
