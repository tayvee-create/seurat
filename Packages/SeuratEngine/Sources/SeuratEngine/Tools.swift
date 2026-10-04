/// The drawing tools.
public enum Tool: String, CaseIterable, Sendable {
    case pencil, fill, eraser, pickColor, brush, line, rectangle, ellipse, roundedRectangle

    public var name: String {
        switch self {
        case .pencil: "Pencil"
        case .fill: "Fill With Colour"
        case .eraser: "Eraser"
        case .pickColor: "Colour Picker"
        case .brush: "Brush"
        case .line: "Line"
        case .rectangle: "Rectangle"
        case .ellipse: "Oval"
        case .roundedRectangle: "Rounded Rectangle"
        }
    }

    public var shapeKind: ShapeKind? {
        switch self {
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .roundedRectangle: .roundedRectangle
        default: nil
        }
    }

    /// Tools that redraw from the original image on every move rather than adding to it.
    var previewsFromOriginal: Bool {
        self == .line || shapeKind != nil
    }
}

/// Which button is drawing. The primary (left) button draws with Colour 1 and the
/// secondary (right) one with Colour 2.
public enum PointerButton: Sendable {
    case primary, secondary
}

/// Colours and per-tool options shared by every tool.
public struct ToolSettings: Equatable, Sendable {
    public static let pencilSizes = [1, 2, 3, 4]
    public static let lineWidths = [1, 3, 5, 8]
    public static let eraserSizes = [4, 6, 8, 10]

    /// Colour 1.
    public var foreground = Color32.black
    /// Colour 2; also what the eraser paints.
    public var background = Color32.white
    public var pencilSize = 1
    /// Shared by Brush, Line and the shapes.
    public var lineWidth = 3
    public var eraserSize = 8
    /// Whether shapes get an outline (in the drawing colour) and a fill (in the other colour).
    public var shapeOutline = true
    public var shapeFill = false
    /// Anti-aliased brush, lines and shapes. Pencil, fill and eraser are always pixel-sharp.
    public var smoothEdges = true

    public init() {}

    public func color(for button: PointerButton) -> Color32 {
        button == .primary ? foreground : background
    }

    /// Outline and fill colours for a shape, or nil where that part isn't drawn.
    /// A left-drag outlines in Colour 1 and fills with Colour 2; a right-drag swaps them.
    public func shapeColors(for button: PointerButton) -> (outline: Color32?, fill: Color32?) {
        let other: PointerButton = button == .primary ? .secondary : .primary
        return (shapeOutline ? color(for: button) : nil, shapeFill ? color(for: other) : nil)
    }

    /// The size choices offered for `tool`, or empty if it has none.
    public static func sizes(for tool: Tool) -> [Int] {
        switch tool {
        case .pencil: pencilSizes
        case .eraser: eraserSizes
        case .brush, .line, .rectangle, .ellipse, .roundedRectangle: lineWidths
        case .fill, .pickColor: []
        }
    }

    /// The current size for `tool`; setting it updates whichever size that tool uses.
    public func size(for tool: Tool) -> Int? {
        switch tool {
        case .pencil: pencilSize
        case .eraser: eraserSize
        case .brush, .line, .rectangle, .ellipse, .roundedRectangle: lineWidth
        case .fill, .pickColor: nil
        }
    }

    public mutating func setSize(_ size: Int, for tool: Tool) {
        switch tool {
        case .pencil: pencilSize = size
        case .eraser: eraserSize = size
        case .brush, .line, .rectangle, .ellipse, .roundedRectangle: lineWidth = size
        case .fill, .pickColor: break
        }
    }
}

/// One press-drag-release of a tool. The app creates a Stroke on pointer down, feeds
/// it every move, and drops it on release; the Stroke edits the bitmap it is given.
public struct Stroke {
    public let tool: Tool
    public let button: PointerButton
    public let settings: ToolSettings

    /// For Pick Colour: the colour under the pointer, applied when the stroke ends.
    public private(set) var pickedColor: Color32?

    private let start: PixelPoint
    private var last: PixelPoint
    /// The image before the stroke, for tools that redraw a preview on every move.
    private let original: Bitmap?
    /// Every point of a smooth brush stroke. It is redrawn whole on each move, because
    /// drawing it piece by piece would double up the soft edges where pieces overlap.
    private var brushPoints: [PixelPoint] = []

    private var isSmoothBrush: Bool {
        tool == .brush && settings.smoothEdges
    }

    public init(tool: Tool, button: PointerButton, settings: ToolSettings, at point: PixelPoint, on bitmap: inout Bitmap) {
        self.tool = tool
        self.button = button
        self.settings = settings
        start = point
        last = point
        original = tool.previewsFromOriginal || (tool == .brush && settings.smoothEdges) ? bitmap : nil

        switch tool {
        case .brush where isSmoothBrush:
            brushPoints = [point]
            bitmap.drawSmoothPath(through: brushPoints, color: settings.color(for: button), width: settings.lineWidth)
        case .pencil, .brush, .eraser, .line, .rectangle, .ellipse, .roundedRectangle:
            draw(from: point, to: point, on: &bitmap)
        case .fill:
            bitmap.floodFill(from: point, with: settings.color(for: button))
        case .pickColor:
            pickedColor = bitmap[point]
        }
    }

    /// `constrained` is Shift held down: lines snap to horizontal, vertical or 45°,
    /// and shapes become squares and circles.
    public mutating func move(to point: PixelPoint, constrained: Bool = false, on bitmap: inout Bitmap) {
        switch tool {
        case .brush where isSmoothBrush:
            guard point != last else { return }
            brushPoints.append(point)
            bitmap = original!
            bitmap.drawSmoothPath(through: brushPoints, color: settings.color(for: button), width: settings.lineWidth)
        case .pencil, .brush, .eraser:
            guard point != last else { return }
            draw(from: last, to: point, on: &bitmap)
        case .line:
            bitmap = original!
            draw(from: start, to: constrained ? Self.snap(point, from: start) : point, on: &bitmap)
        case .rectangle, .ellipse, .roundedRectangle:
            bitmap = original!
            draw(from: start, to: constrained ? Self.square(point, from: start) : point, on: &bitmap)
        case .fill:
            break
        case .pickColor:
            if let color = bitmap[point] { pickedColor = color }
        }
        last = point
    }

    private func draw(from a: PixelPoint, to b: PixelPoint, on bitmap: inout Bitmap) {
        switch tool {
        case .pencil:
            bitmap.drawLine(from: a, to: b, color: settings.color(for: button), width: settings.pencilSize, squarePen: true)
        case .line where settings.smoothEdges:
            bitmap.drawSmoothPath(through: [a, b], color: settings.color(for: button), width: settings.lineWidth)
        case .brush, .line:
            bitmap.drawLine(from: a, to: b, color: settings.color(for: button), width: settings.lineWidth)
        case .eraser:
            let size = settings.eraserSize
            Bitmap.forEachLinePoint(from: a, to: b) { p in
                let origin = PixelPoint(x: p.x - size / 2, y: p.y - size / 2)
                switch button {
                case .primary:
                    bitmap.fillRect(origin: origin, width: size, height: size, color: settings.background)
                case .secondary:
                    // The colour eraser: only Colour 1 is rubbed out.
                    bitmap.replaceRect(origin: origin, width: size, height: size, with: settings.background) {
                        $0 == settings.foreground
                    }
                }
            }
        case .rectangle, .ellipse, .roundedRectangle:
            let colors = settings.shapeColors(for: button)
            if settings.smoothEdges {
                bitmap.drawSmoothShape(tool.shapeKind!, in: PixelRect(a, b), outline: colors.outline, fill: colors.fill,
                                       lineWidth: settings.lineWidth)
            } else {
                bitmap.drawShape(tool.shapeKind!, in: PixelRect(a, b), outline: colors.outline, fill: colors.fill,
                                 lineWidth: settings.lineWidth)
            }
        case .fill, .pickColor:
            break
        }
    }

    /// Moves `point` so the rectangle from `origin` is square, keeping the longer side.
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
}
