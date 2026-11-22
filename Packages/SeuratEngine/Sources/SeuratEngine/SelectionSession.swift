import CoreGraphics

/// One selection from first press until it's committed, like ShapeSession does for
/// shapes. A selection starts as a marquee over the picture; the first move, stretch
/// or transform lifts its pixels off (leaving Colour 2 behind) so they float above
/// the picture until committed. Pasted images start out floating.
public struct SelectionSession {
    public enum Mode: Sendable {
        case rectangle, freeForm
    }

    public enum Phase: Equatable, Sendable {
        case drawing, selected
    }

    public let mode: Mode
    /// The picture before the selection did anything, for undo.
    public let original: Bitmap
    /// Colour 2 when the selection was made: it fills the hole left by lifting.
    public let fillColor: Color32
    public private(set) var phase: Phase = .drawing
    /// Where the selected pixels are, and the size they're stretched to.
    public private(set) var frame: PixelRect
    /// The free-form outline while it's being drawn.
    public private(set) var lasso: [PixelPoint] = []
    /// True once the selection has changed the picture (lifted, moved, pasted…).
    public private(set) var isModified = false

    /// The selected pixels at their own size, see-through outside a free-form outline.
    private var content: Bitmap?
    /// The picture under the floating pixels: the original, with a Colour 2 hole
    /// where they were lifted from.
    private var base: Bitmap
    private var isLifted = false

    private enum Drag {
        case create(PixelPoint)
        case lasso
        case move(from: PixelPoint, start: PixelRect)
        case resize(handle: Int, start: PixelRect)
    }

    private var drag: Drag?
    /// The area last drawn by `render(onto:)`, which the next render puts back first.
    private var drawnRegion: PixelRect?

    /// Starts drawing a selection at `point`.
    public init(mode: Mode, at point: PixelPoint, original: Bitmap, fillColor: Color32) {
        self.mode = mode
        self.original = original
        self.fillColor = fillColor
        base = original
        frame = PixelRect(point, point)
        if mode == .freeForm { lasso = [point] }
        drag = mode == .freeForm ? .lasso : .create(point)
    }

    /// A selection of the whole picture (Select all).
    public static func all(of picture: Bitmap, fillColor: Color32) -> SelectionSession {
        var session = SelectionSession(mode: .rectangle, at: PixelPoint(x: 0, y: 0), original: picture, fillColor: fillColor)
        session.frame = PixelRect(PixelPoint(x: 0, y: 0), PixelPoint(x: picture.width - 1, y: picture.height - 1))
        session.finishDrawing()
        return session
    }

    /// `image` floating over `picture` with its top-left at `origin`. If it doesn't
    /// fit, the picture grows (filled with `fillColor`) so it does, as in Paint.
    public static func pasting(_ image: Bitmap, at origin: PixelPoint, onto picture: Bitmap, fillColor: Color32) -> SelectionSession {
        let origin = PixelPoint(x: max(origin.x, 0), y: max(origin.y, 0))
        var session = SelectionSession(mode: .rectangle, at: origin, original: picture, fillColor: fillColor)
        let width = max(picture.width, origin.x + image.width), height = max(picture.height, origin.y + image.height)
        if width != picture.width || height != picture.height {
            var grown = Bitmap(width: width, height: height, fill: fillColor)
            grown.stamp(picture, at: PixelPoint(x: 0, y: 0))
            session.base = grown
        }
        session.frame = PixelRect(origin, PixelPoint(x: origin.x + image.width - 1, y: origin.y + image.height - 1))
        session.content = image
        session.isLifted = true
        session.isModified = true
        session.phase = .selected
        session.drag = nil
        return session
    }

    // MARK: Rendering

    /// The picture with the selection as it now stands.
    public func rendered(with settings: ToolSettings) -> Bitmap {
        guard isLifted, let content else { return original }
        var picture = base
        let stretched = content.resized(width: frame.width, height: frame.height, smooth: settings.smoothEdges)
        picture.stamp(stretched, at: PixelPoint(x: frame.minX, y: frame.minY),
                      transparentColor: settings.transparentSelection ? settings.background : nil)
        return picture
    }

    /// Redraws the selection on `bitmap` (which must be the picture this session drew
    /// on last), putting back only the area it covered before rather than copying the
    /// whole picture: much faster on big pictures.
    /// Returns the area that changed, or nil if the whole picture was replaced.
    @discardableResult
    public mutating func render(onto bitmap: inout Bitmap, settings: ToolSettings) -> PixelRect? {
        guard isLifted, let content else { return drawnRegion }
        var changed: PixelRect?
        if let drawnRegion, bitmap.width == base.width, bitmap.height == base.height {
            bitmap.restore(drawnRegion, from: base)
            changed = drawnRegion.union(frame)
        } else {
            bitmap = base
        }
        let stretched = content.resized(width: frame.width, height: frame.height, smooth: settings.smoothEdges)
        bitmap.stamp(stretched, at: PixelPoint(x: frame.minX, y: frame.minY),
                     transparentColor: settings.transparentSelection ? settings.background : nil)
        drawnRegion = frame
        return changed
    }

    /// The selected pixels as they now look, fully opaque (Colour 2 outside a
    /// free-form outline), for Copy and Crop.
    public func selectedPixels(smooth: Bool) -> Bitmap? {
        guard let content else { return nil }
        return content.resized(width: frame.width, height: frame.height, smooth: smooth).flattened(onto: fillColor)
    }

    /// The selected pixels as they now look, see-through outside a free-form outline,
    /// for working out the selection's colour.
    public func selectedContent(smooth: Bool) -> Bitmap? {
        content?.resized(width: frame.width, height: frame.height, smooth: smooth)
    }

    /// The picture with the selection removed (Delete and Cut): its pixels lifted off,
    /// leaving Colour 2 behind.
    public mutating func deleted() -> Bitmap {
        lift()
        return base
    }

    /// Replaces the selected pixels with `transform` of them (rotate, flip, resize…),
    /// keeping the top-left corner where it is.
    public mutating func transformContent(smooth: Bool, _ transform: (Bitmap) -> Bitmap) {
        guard let current = content?.resized(width: frame.width, height: frame.height, smooth: smooth) else { return }
        lift()
        let result = transform(current)
        content = result
        frame = PixelRect(PixelPoint(x: frame.minX, y: frame.minY),
                          PixelPoint(x: frame.minX + result.width - 1, y: frame.minY + result.height - 1))
    }

    /// True if drawing ended without selecting anything worth keeping.
    public var isEmpty: Bool { content == nil }

    public var isDragging: Bool { drag != nil }

    // MARK: Pointer input

    /// A press while selected: on a handle stretches, inside moves, outside commits.
    public mutating func press(at point: PixelPoint, tolerance: Double = 3) -> ShapeSession.PressResult {
        guard phase == .selected else { return .handled }
        let p = point.centre
        // The nearest handle within reach, unless the press is clearly inside the
        // selection: on a small selection the handles crowd its middle.
        let clearlyInside = frame.edges.insetBy(dx: 1, dy: 1).contains(p)
        let nearest = handles.indices.min { hypot(handles[$0].x - p.x, handles[$0].y - p.y) < hypot(handles[$1].x - p.x, handles[$1].y - p.y) }
        if !clearlyInside, let handle = nearest, hypot(handles[handle].x - p.x, handles[handle].y - p.y) <= max(tolerance, 1) {
            drag = .resize(handle: handle, start: frame)
            return .handled
        }
        if frame.edges.insetBy(dx: -tolerance, dy: -tolerance).contains(p) {
            drag = .move(from: point, start: frame)
            return .handled
        }
        return .outside
    }

    /// `constrained` is Shift: a square marquee.
    public mutating func drag(to point: PixelPoint, constrained: Bool = false) {
        switch drag {
        case .create(let start):
            frame = PixelRect(start, constrained ? ShapeSession.square(point, from: start) : point)
        case .lasso:
            if lasso.last != point { lasso.append(point) }
        case .move(let from, let start):
            lift()
            let dx = point.x - from.x, dy = point.y - from.y
            frame = PixelRect(PixelPoint(x: start.minX + dx, y: start.minY + dy), PixelPoint(x: start.maxX + dx, y: start.maxY + dy))
        case .resize(let handle, let start):
            lift()
            var x0 = start.minX, x1 = start.maxX, y0 = start.minY, y1 = start.maxY
            if [0, 6, 7].contains(handle) { x0 = point.x }
            if [2, 3, 4].contains(handle) { x1 = point.x }
            if [0, 1, 2].contains(handle) { y0 = point.y }
            if [4, 5, 6].contains(handle) { y1 = point.y }
            frame = PixelRect(PixelPoint(x: x0, y: y0), PixelPoint(x: x1, y: y1))
        case nil:
            break
        }
    }

    public mutating func release() {
        switch drag {
        case .create:
            // A click without a drag selects nothing.
            if frame.width > 1 || frame.height > 1 {
                finishDrawing()
            }
            phase = .selected
        case .lasso:
            if Set(lasso).count >= 3 {
                frame = PixelRect(PixelPoint(x: lasso.map(\.x).min()!, y: lasso.map(\.y).min()!),
                                  PixelPoint(x: lasso.map(\.x).max()!, y: lasso.map(\.y).max()!))
                finishDrawing()
            }
            phase = .selected
            lasso = []
        default:
            break
        }
        drag = nil
    }

    // MARK: Handles

    /// Eight handles round the selection, clockwise from the top left, once drawn.
    public var handles: [CGPoint] {
        guard phase == .selected, content != nil else { return [] }
        let r = frame.edges
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY),
                CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)]
    }

    /// The dashed marquee: the rectangle being dragged, or round the selection.
    public var marquee: CGRect? {
        if mode == .freeForm, phase == .drawing { return nil }
        return frame.edges
    }

    /// The free-form outline being drawn, through pixel centres.
    public var lassoPath: [CGPoint] {
        lasso.map(\.centre)
    }

    // MARK: Internals

    /// Takes a copy of the selected pixels, see-through outside a free-form outline.
    private mutating func finishDrawing() {
        var pixels = original.cropped(to: frame)
        if mode == .freeForm {
            let outline = lasso.map(\.centre)
            for y in 0..<frame.height {
                for x in 0..<frame.width {
                    let centre = CGPoint(x: Double(frame.minX + x) + 0.5, y: Double(frame.minY + y) + 0.5)
                    if !ShapeKind.polygon(outline, contains: centre) {
                        pixels.pixels[y * frame.width + x] = 0
                    }
                }
            }
        }
        content = pixels
    }

    /// Lifts the selected pixels off the picture, leaving Colour 2 behind.
    private mutating func lift() {
        guard !isLifted, let content else { return }
        isLifted = true
        isModified = true
        // Colour 2 everywhere the selection covers (inside its outline).
        var hole = content
        for i in hole.pixels.indices {
            hole.pixels[i] = hole.pixels[i] >> 24 >= 0x80 ? fillColor.argb : 0
        }
        base.stamp(hole, at: PixelPoint(x: frame.minX, y: frame.minY))
    }
}

extension PixelRect {
    /// A rectangle `width` × `height` pixels with its top-left at `origin`.
    public init(origin: PixelPoint, width: Int, height: Int) {
        self.init(origin, PixelPoint(x: origin.x + width - 1, y: origin.y + height - 1))
    }
}
