/// The drawing tools, in the order they appear in the tool box.
public enum Tool: String, CaseIterable, Sendable {
    case eraser, fill, pickColor, pencil, line, rectangle, ellipse, roundedRectangle

    public var name: String {
        switch self {
        case .eraser: "Eraser"
        case .fill: "Fill With Colour"
        case .pickColor: "Pick Colour"
        case .pencil: "Pencil"
        case .line: "Line"
        case .rectangle: "Rectangle"
        case .ellipse: "Ellipse"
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

    /// Line and the shapes share one line width, as in Paint.
    public var usesLineWidth: Bool {
        self == .line || shapeKind != nil
    }
}

/// Which button is drawing. Paint draws with the foreground colour on the primary
/// (left) button and the background colour on the secondary (right) one.
public enum PointerButton: Sendable {
    case primary, secondary
}

/// Colours and per-tool options shared by every tool.
public struct ToolSettings: Equatable, Sendable {
    public static let lineWidths = [1, 2, 3, 4, 5]
    public static let eraserSizes = [4, 6, 8, 10]

    public var foreground = Color32.black
    public var background = Color32.white
    /// Shared by Line and the shapes.
    public var lineWidth = 1
    public var eraserSize = 8
    public var fillMode = FillMode.outline

    public init() {}

    public func color(for button: PointerButton) -> Color32 {
        button == .primary ? foreground : background
    }

    /// Outline and fill colours for a shape, or nil where that part isn't drawn.
    public func shapeColors(for button: PointerButton) -> (outline: Color32?, fill: Color32?) {
        let main = color(for: button)
        let other = color(for: button == .primary ? .secondary : .primary)
        switch fillMode {
        case .outline: return (main, nil)
        case .outlineAndFill: return (main, other)
        case .fill: return (nil, main)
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

    public init(tool: Tool, button: PointerButton, settings: ToolSettings, at point: PixelPoint, on bitmap: inout Bitmap) {
        self.tool = tool
        self.button = button
        self.settings = settings
        start = point
        last = point
        original = tool.usesLineWidth ? bitmap : nil

        switch tool {
        case .pencil, .eraser, .line, .rectangle, .ellipse, .roundedRectangle:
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
        case .pencil, .eraser:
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
            bitmap.drawLine(from: a, to: b, color: settings.color(for: button))
        case .line:
            bitmap.drawLine(from: a, to: b, color: settings.color(for: button), width: settings.lineWidth)
        case .eraser:
            let size = settings.eraserSize
            Bitmap.forEachLinePoint(from: a, to: b) { p in
                let origin = PixelPoint(x: p.x - size / 2, y: p.y - size / 2)
                switch button {
                case .primary:
                    bitmap.fillRect(origin: origin, width: size, height: size, color: settings.background)
                case .secondary:
                    // Paint's colour eraser: only the foreground colour is rubbed out.
                    bitmap.replaceRect(origin: origin, width: size, height: size, with: settings.background) {
                        $0 == settings.foreground
                    }
                }
            }
        case .rectangle, .ellipse, .roundedRectangle:
            let colors = settings.shapeColors(for: button)
            bitmap.drawShape(tool.shapeKind!, in: PixelRect(a, b), outline: colors.outline, fill: colors.fill,
                             lineWidth: settings.lineWidth)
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
