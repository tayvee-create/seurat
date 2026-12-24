import CoreGraphics

/// A shape's geometry and which button drew it. Colours, size, outline/fill and
/// smoothing come from the current ToolSettings each time it's drawn, so changing
/// them in the ribbon restyles a shape that's still being edited.
public struct DrawnShape: Equatable, Sendable {
    public enum Geometry: Equatable, Sendable {
        /// A box-drawn shape between two opposite corner pixels.
        case box(ShapeKind, PixelPoint, PixelPoint)
        case line(PixelPoint, PixelPoint)
        /// A cubic Bézier from start to end, bent by two control points.
        case curve(start: PixelPoint, end: PixelPoint, control1: PixelPoint, control2: PixelPoint)
        case polygon([PixelPoint])
    }

    public var geometry: Geometry
    public let button: PointerButton

    /// Every point that defines the shape.
    var points: [PixelPoint] {
        switch geometry {
        case .box(_, let a, let b), .line(let a, let b): [a, b]
        case .curve(let s, let e, let c1, let c2): [s, e, c1, c2]
        case .polygon(let points): points
        }
    }

    /// The same shape with its points replaced, in the order `points` lists them.
    func with(points p: [PixelPoint]) -> DrawnShape {
        var copy = self
        switch geometry {
        case .box(let kind, _, _): copy.geometry = .box(kind, p[0], p[1])
        case .line: copy.geometry = .line(p[0], p[1])
        case .curve: copy.geometry = .curve(start: p[0], end: p[1], control1: p[2], control2: p[3])
        case .polygon: copy.geometry = .polygon(p)
        }
        return copy
    }

    /// The pixels the shape spans, in pixel-edge coordinates. The selection box and
    /// its handles sit on this rectangle.
    public var bounds: CGRect {
        if case .curve(let s, let e, let c1, let c2) = geometry {
            // Fit the visible curve, not the control points, which usually lie outside it.
            let path = CGMutablePath()
            path.move(to: s.centre)
            path.addCurve(to: e.centre, control1: c1.centre, control2: c2.centre)
            let box = path.boundingBoxOfPath
            let minX = (box.minX - 0.5).rounded(.down), minY = (box.minY - 0.5).rounded(.down)
            return CGRect(x: minX, y: minY,
                          width: max((box.maxX - 0.5).rounded(.down) - minX + 1, 1),
                          height: max((box.maxY - 0.5).rounded(.down) - minY + 1, 1))
        }
        let xs = points.map(\.x), ys = points.map(\.y)
        let minX = xs.min()!, minY = ys.min()!
        return CGRect(x: minX, y: minY, width: xs.max()! - minX + 1, height: ys.max()! - minY + 1)
    }

    public func draw(on bitmap: inout Bitmap, settings: ToolSettings) {
        let smooth = settings.smoothEdges
        switch geometry {
        case .box(let kind, let a, let b):
            let colors = settings.shapeColors(for: button)
            let mirror = ShapeMirror(x: b.x < a.x, y: b.y < a.y)
            if smooth {
                bitmap.drawSmoothShape(kind, in: PixelRect(a, b), outline: colors.outline, fill: colors.fill,
                                       lineWidth: settings.lineWidth, mirror: mirror)
            } else {
                bitmap.drawShape(kind, in: PixelRect(a, b), outline: colors.outline, fill: colors.fill,
                                 lineWidth: settings.lineWidth, mirror: mirror)
            }
        case .line(let a, let b):
            let color = settings.color(for: button)
            if smooth {
                bitmap.drawSmoothPath(through: [a, b], color: color, width: settings.lineWidth)
            } else {
                bitmap.drawLine(from: a, to: b, color: color, width: settings.lineWidth)
            }
        case .curve(let s, let e, let c1, let c2):
            bitmap.drawCurve(from: s, to: e, control1: c1, control2: c2, color: settings.color(for: button),
                             width: settings.lineWidth, antialiased: smooth)
        case .polygon(let points):
            let colors = settings.shapeColors(for: button)
            bitmap.drawPolygon(points, outline: colors.outline, fill: colors.fill, lineWidth: settings.lineWidth, antialiased: smooth)
        }
    }
}

/// One shape from first press until it's committed. It goes through:
/// - drawing: the first drag, from corner to corner (or along the first side);
/// - bending (curve only): two more drags pull the curve towards the pointer;
/// - adding points (polygon only): each click adds a corner; a double-click or a
///   click on the first corner closes it;
/// - editing: the shape sits in a selection box that can be moved and resized
///   until the app commits it.
/// The image under the shape is kept, so every change redraws from it.
public struct ShapeSession {
    public enum Phase: Equatable, Sendable {
        case drawing, bending(Int), addingPoints, editing
    }

    public enum PressResult: Sendable {
        /// The session used the press.
        case handled
        /// The press was outside the shape: commit it and treat the press afresh.
        case outside
    }

    public let tool: Tool
    public let original: Bitmap
    public private(set) var shape: DrawnShape
    public private(set) var phase: Phase = .drawing

    private enum Drag {
        case create
        case bend(Int)
        case addPoint
        case move(from: PixelPoint, start: DrawnShape)
        case resize(handle: Int, start: DrawnShape)
        case endpoint(Int)
    }

    private var drag: Drag? = .create
    /// The area last drawn by `render(onto:)`, which the next render puts back first.
    private var drawnRegion: PixelRect?

    public init(tool: Tool, button: PointerButton, at point: PixelPoint, original: Bitmap) {
        precondition(tool.isShape, "\(tool) isn't a shape tool")
        self.tool = tool
        self.original = original
        let geometry: DrawnShape.Geometry
        switch tool {
        case .line: geometry = .line(point, point)
        case .curve: geometry = .curve(start: point, end: point, control1: point, control2: point)
        case .polygon: geometry = .polygon([point, point])
        default: geometry = .box(tool.shapeKind!, point, point)
        }
        shape = DrawnShape(geometry: geometry, button: button)
    }

    /// The original image with the shape drawn on it.
    public func rendered(with settings: ToolSettings) -> Bitmap {
        var bitmap = original
        shape.draw(on: &bitmap, settings: settings)
        return bitmap
    }

    /// Redraws the shape on `bitmap` (which must be the picture this session drew on
    /// last), putting back only the area it covered before rather than copying the
    /// whole original: much faster on big pictures.
    /// Returns the area that changed (where the shape was and is now).
    @discardableResult
    public mutating func render(onto bitmap: inout Bitmap, settings: ToolSettings) -> PixelRect? {
        let previous = drawnRegion
        if let drawnRegion {
            bitmap.restore(drawnRegion, from: original)
        } else if bitmap.width != original.width || bitmap.height != original.height {
            bitmap = original
        }
        shape.draw(on: &bitmap, settings: settings)
        let region = paintedRegion(lineWidth: settings.lineWidth)
        drawnRegion = region
        return previous.map { $0.union(region) } ?? region
    }

    /// Everything the shape can paint: its box plus room for thick, mitred or
    /// soft-edged outlines.
    private func paintedRegion(lineWidth: Int) -> PixelRect {
        let box = shape.bounds
        // Mitred corners reach up to miterLimit line widths past a corner.
        let margin = Int(Bitmap.miterLimit.rounded(.up)) * lineWidth + 3
        return PixelRect(PixelPoint(x: Int(box.minX), y: Int(box.minY)),
                         PixelPoint(x: Int(box.maxX) - 1, y: Int(box.maxY) - 1)).expanded(by: margin)
    }

    /// True if the first drag ended where it began, leaving nothing worth keeping.
    public var isEmpty: Bool {
        Set(shape.points).count == 1
    }

    /// Whether a drag is in progress.
    public var isDragging: Bool { drag != nil }

    // MARK: Pointer input

    /// A new press while the session is active. `tolerance` is how far, in image
    /// pixels, the press may miss a handle or the shape and still count.
    public mutating func press(at point: PixelPoint, clickCount: Int = 1, tolerance: Double = 3) -> PressResult {
        switch phase {
        case .drawing:
            return .handled
        case .bending(let index):
            drag = .bend(index)
            bend(index, to: point)
            return .handled
        case .addingPoints:
            guard case .polygon(var points) = shape.geometry else { return .handled }
            if clickCount >= 2 || (points.count >= 3 && Self.distance(point, points[0]) <= max(tolerance, 3)) {
                phase = .editing
                drag = nil
                return .handled
            }
            points.append(point)
            shape.geometry = .polygon(points)
            drag = .addPoint
            return .handled
        case .editing:
            if let handle = handle(at: point, tolerance: tolerance) {
                if case .line = shape.geometry {
                    drag = .endpoint(handle)
                } else {
                    drag = .resize(handle: handle, start: shape)
                }
                return .handled
            }
            if hitsShape(point, tolerance: tolerance) {
                drag = .move(from: point, start: shape)
                return .handled
            }
            return .outside
        }
    }

    /// `constrained` is Shift: lines snap to 45° steps and boxes become square.
    public mutating func drag(to point: PixelPoint, constrained: Bool = false) {
        switch drag {
        case .create:
            switch shape.geometry {
            case .box(let kind, let a, _):
                shape.geometry = .box(kind, a, constrained ? Self.square(point, from: a) : point)
            case .line(let a, _):
                shape.geometry = .line(a, constrained ? Self.snap(point, from: a) : point)
            case .curve(let s, _, _, _):
                let e = constrained ? Self.snap(point, from: s) : point
                shape.geometry = .curve(start: s, end: e, control1: s, control2: e)
            case .polygon(let points):
                moveLastPolygonPoint(to: point, constrained: constrained, points: points)
            }
        case .bend(let index):
            bend(index, to: point)
        case .addPoint:
            if case .polygon(let points) = shape.geometry {
                moveLastPolygonPoint(to: point, constrained: constrained, points: points)
            }
        case .move(let from, let start):
            let dx = point.x - from.x, dy = point.y - from.y
            shape = start.with(points: start.points.map { PixelPoint(x: $0.x + dx, y: $0.y + dy) })
        case .resize(let handle, let start):
            resize(start, handle: handle, to: point)
        case .endpoint(let index):
            guard case .line(let a, let b) = shape.geometry else { break }
            let fixed = index == 0 ? b : a
            let moved = constrained ? Self.snap(point, from: fixed) : point
            shape.geometry = index == 0 ? .line(moved, b) : .line(a, moved)
        case nil:
            break
        }
    }

    public mutating func release() {
        switch drag {
        case .create:
            switch tool {
            case .curve: phase = .bending(0)
            case .polygon: phase = .addingPoints
            default: phase = .editing
            }
        case .bend(0):
            phase = .bending(1)
        case .bend:
            phase = .editing
        default:
            break
        }
        drag = nil
    }

    // MARK: Handles

    /// Where the handles are, in image coordinates: the two ends of a line, or the
    /// eight points around the selection box (corners and edge midpoints, clockwise
    /// from the top left). Empty until the shape is being edited.
    public var handles: [CGPoint] {
        guard phase == .editing else { return [] }
        if case .line(let a, let b) = shape.geometry {
            return [a.centre, b.centre]
        }
        let r = shape.bounds
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY),
                CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)]
    }

    /// The dashed box drawn round the shape while it's being edited (none for lines).
    public var selectionBox: CGRect? {
        guard phase == .editing else { return nil }
        if case .line = shape.geometry { return nil }
        return shape.bounds
    }

    private func handle(at point: PixelPoint, tolerance: Double) -> Int? {
        let p = point.centre
        return handles.indices.min { Self.distance(handles[$0], p) < Self.distance(handles[$1], p) }
            .flatMap { Self.distance(handles[$0], p) <= max(tolerance, 1) ? $0 : nil }
    }

    private func hitsShape(_ point: PixelPoint, tolerance: Double) -> Bool {
        let p = point.centre
        if case .line(let a, let b) = shape.geometry {
            return Self.distance(p, toSegment: a.centre, b.centre) <= max(tolerance, 3)
        }
        return shape.bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(p)
    }

    // MARK: Geometry changes

    private mutating func bend(_ index: Int, to point: PixelPoint) {
        guard case .curve(let s, let e, let c1, _) = shape.geometry else { return }
        // The first bend pulls both control points; the second refines the far one.
        shape.geometry = index == 0
            ? .curve(start: s, end: e, control1: point, control2: point)
            : .curve(start: s, end: e, control1: c1, control2: point)
    }

    private mutating func moveLastPolygonPoint(to point: PixelPoint, constrained: Bool, points: [PixelPoint]) {
        var points = points
        let previous = points[points.count - 2]
        points[points.count - 1] = constrained ? Self.snap(point, from: previous) : point
        shape.geometry = .polygon(points)
    }

    /// Drags one handle of `start`'s selection box to `point` and fits the shape into
    /// the new box. Dragging past the opposite edge flips the shape over.
    private mutating func resize(_ start: DrawnShape, handle: Int, to point: PixelPoint) {
        let old = start.bounds
        // The box as whole pixels: first and last column and row.
        var x0 = Int(old.minX), x1 = Int(old.maxX) - 1
        var y0 = Int(old.minY), y1 = Int(old.maxY) - 1
        if [0, 6, 7].contains(handle) { x0 = point.x }
        if [2, 3, 4].contains(handle) { x1 = point.x }
        if [0, 1, 2].contains(handle) { y0 = point.y }
        if [4, 5, 6].contains(handle) { y1 = point.y }

        if case .box(let kind, let a, let b) = start.geometry {
            // Keeps the way it was dragged, which says where a speech bubble's tail is.
            if b.x < a.x { swap(&x0, &x1) }
            if b.y < a.y { swap(&y0, &y1) }
            shape.geometry = .box(kind, PixelPoint(x: x0, y: y0), PixelPoint(x: x1, y: y1))
            return
        }
        // Map the old box's edges onto the new one, keeping track of which way round
        // they are so points mirror when the box flips, then scale every point.
        func edges(_ first: Int, _ last: Int) -> (CGFloat, CGFloat) {
            first <= last ? (CGFloat(first), CGFloat(last + 1)) : (CGFloat(first + 1), CGFloat(last))
        }
        let (left, right) = edges(x0, x1), (top, bottom) = edges(y0, y1)
        let sx = (right - left) / old.width, sy = (bottom - top) / old.height
        shape = start.with(points: start.points.map { p in
            PixelPoint(x: Int((left + (CGFloat(p.x) + 0.5 - old.minX) * sx - 0.5).rounded()),
                       y: Int((top + (CGFloat(p.y) + 0.5 - old.minY) * sy - 0.5).rounded()))
        })
    }

    // MARK: Helpers

    /// Moves `point` so the box from `origin` is square, keeping the longer side.
    static func square(_ point: PixelPoint, from origin: PixelPoint) -> PixelPoint {
        let dx = point.x - origin.x, dy = point.y - origin.y
        let side = max(abs(dx), abs(dy))
        return PixelPoint(x: origin.x + (dx < 0 ? -side : side), y: origin.y + (dy < 0 ? -side : side))
    }

    /// Snaps `point` to the nearest horizontal, vertical or 45° line through `origin`.
    static func snap(_ point: PixelPoint, from origin: PixelPoint) -> PixelPoint {
        let dx = point.x - origin.x, dy = point.y - origin.y
        let tan22_5 = 0.4142
        if Double(abs(dy)) < Double(abs(dx)) * tan22_5 {
            return PixelPoint(x: point.x, y: origin.y)
        }
        if Double(abs(dx)) < Double(abs(dy)) * tan22_5 {
            return PixelPoint(x: origin.x, y: point.y)
        }
        let length = max(abs(dx), abs(dy))
        return PixelPoint(x: origin.x + (dx < 0 ? -length : length), y: origin.y + (dy < 0 ? -length : length))
    }

    static func distance(_ a: PixelPoint, _ b: PixelPoint) -> Double {
        distance(a.centre, b.centre)
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }

    static func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return distance(p, a) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return distance(p, CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }
}
