/// The drawing tools.
public enum Tool: String, CaseIterable, Sendable {
    case select, freeFormSelect
    case pencil, fill, eraser, pickColor, magnifier, brush, text
    /// Stamps numbered badges, 1, 2, 3…, one for each click.
    case step
    /// Drags the view round a zoomed-in picture; draws nothing.
    case hand
    case line, curve, ellipse, rectangle, roundedRectangle, polygon
    case triangle, rightTriangle, diamond, pentagon, hexagon
    case rightArrow, leftArrow, upArrow, downArrow
    case fourPointStar, fivePointStar, sixPointStar
    case roundedCallout, ovalCallout
    case heart, lightning

    /// The Shapes gallery, in order.
    public static let shapes: [Tool] = [
        .line, .curve, .ellipse, .rectangle, .roundedRectangle, .polygon,
        .triangle, .rightTriangle, .diamond, .pentagon, .hexagon,
        .rightArrow, .leftArrow, .upArrow, .downArrow,
        .fourPointStar, .fivePointStar, .sixPointStar,
        .roundedCallout, .ovalCallout, .heart, .lightning,
    ]

    public var name: String {
        switch self {
        case .select: "Select"
        case .freeFormSelect: "Free-form Select"
        case .pencil: "Pencil"
        case .fill: "Fill With Colour"
        case .eraser: "Eraser"
        case .pickColor: "Colour Picker"
        case .magnifier: "Magnifier"
        case .hand: "Hand"
        case .brush: "Brush"
        case .text: "Text"
        case .step: "Numbered Steps"
        case .line: "Line"
        case .curve: "Curve"
        case .ellipse: "Oval"
        case .rectangle: "Rectangle"
        case .roundedRectangle: "Rounded Rectangle"
        case .polygon: "Polygon"
        case .triangle: "Triangle"
        case .rightTriangle: "Right-angled Triangle"
        case .diamond: "Diamond"
        case .pentagon: "Pentagon"
        case .hexagon: "Hexagon"
        case .rightArrow: "Right Arrow"
        case .leftArrow: "Left Arrow"
        case .upArrow: "Up Arrow"
        case .downArrow: "Down Arrow"
        case .fourPointStar: "Four-point Star"
        case .fivePointStar: "Five-point Star"
        case .sixPointStar: "Six-point Star"
        case .roundedCallout: "Rounded Speech Bubble"
        case .ovalCallout: "Oval Speech Bubble"
        case .heart: "Heart"
        case .lightning: "Lightning"
        }
    }

    /// The box-drawn shape this tool makes, if any.
    public var shapeKind: ShapeKind? {
        switch self {
        case .ellipse: .ellipse
        case .rectangle: .rectangle
        case .roundedRectangle: .roundedRectangle
        case .triangle: .triangle
        case .rightTriangle: .rightTriangle
        case .diamond: .diamond
        case .pentagon: .pentagon
        case .hexagon: .hexagon
        case .rightArrow: .rightArrow
        case .leftArrow: .leftArrow
        case .upArrow: .upArrow
        case .downArrow: .downArrow
        case .fourPointStar: .fourPointStar
        case .fivePointStar: .fivePointStar
        case .sixPointStar: .sixPointStar
        case .roundedCallout: .roundedCallout
        case .ovalCallout: .ovalCallout
        case .heart: .heart
        case .lightning: .lightning
        default: nil
        }
    }

    /// Tools that make an editable shape (a ShapeSession) rather than a freehand stroke.
    public var isShape: Bool {
        Self.shapes.contains(self)
    }

    /// The selection tools, which make a SelectionSession.
    public var isSelection: Bool {
        self == .select || self == .freeFormSelect
    }

    /// Shapes with an inside, which take the Outline and Fill options.
    public var isClosedShape: Bool {
        self == .polygon || shapeKind != nil
    }
}

/// Which button is drawing. The primary (left) button draws with Colour 1 and the
/// secondary (right) one with Colour 2.
public enum PointerButton: Sendable {
    case primary, secondary
}

/// Colours and per-tool options shared by every tool.
public struct ToolSettings: Equatable, Sendable {
    public static let pencilSizes = Array(1...14)
    /// Shared by the brush and the shapes, so the size stays put when switching between them.
    public static let lineWidths = Array(1...14)
    public static let eraserSizes = [4, 6, 8, 10]
    /// How wide the numbered badges are.
    public static let stepSizes = [20, 28, 36, 48, 64]
    public static let stepNumbers = 1...999

    /// Colour 1.
    public var foreground = Color32.black
    /// Colour 2; also what the eraser paints.
    public var background = Color32.white
    public var pencilSize = 1
    /// Shared by the brush and all the shapes.
    public var lineWidth = 3
    public var eraserSize = 8
    public var stepSize = 36
    /// The number the next badge gets.
    public var stepNumber = 1
    /// Whether shapes get an outline (in the drawing colour) and a fill (in the other colour).
    public var shapeOutline = true
    public var shapeFill = false
    /// Anti-aliased brush and shapes. Pencil, fill and eraser are always pixel-sharp.
    public var smoothEdges = true
    /// Selections and pastes treat Colour 2 as see-through when stamped.
    public var transparentSelection = false
    /// The Text tool's font, and whether its box is filled with Colour 2.
    public var textStyle = TextStyle()
    public var textOpaque = false
    /// Which brush the Brushes button paints with.
    public var brushKind = BrushKind.brush
    /// Apple Pencil pressure narrows brush strokes when pressing lightly.
    public var pressureSensitive = true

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
        case .step: stepSizes
        case .fill, .pickColor, .magnifier, .select, .freeFormSelect, .text: []
        default: lineWidths
        }
    }

    /// The current size for `tool`; setting it updates whichever size that tool uses.
    public func size(for tool: Tool) -> Int? {
        switch tool {
        case .pencil: pencilSize
        case .eraser: eraserSize
        case .step: stepSize
        case .fill, .pickColor, .magnifier, .select, .freeFormSelect, .text: nil
        default: lineWidth
        }
    }

    public mutating func setSize(_ size: Int, for tool: Tool) {
        switch tool {
        case .pencil: pencilSize = size
        case .eraser: eraserSize = size
        case .step: stepSize = size
        case .fill, .pickColor, .magnifier, .select, .freeFormSelect, .text: break
        default: lineWidth = size
        }
    }
}

/// One press-drag-release of a freehand tool: pencil, brush, eraser, fill, colour
/// picker or numbered step. Shapes use ShapeSession instead, since they stay editable after drawing.
/// The app creates a Stroke on pointer down, feeds it every move, and drops it on
/// release; the Stroke edits the bitmap it is given.
public struct Stroke {
    public let tool: Tool
    public let button: PointerButton
    public let settings: ToolSettings

    /// For the colour picker: the colour under the pointer, applied when the stroke ends.
    public private(set) var pickedColor: Color32?

    /// The pixels the last call (init or move) may have changed, for redrawing just
    /// that part of the screen; nil means "possibly anywhere" (the fill).
    public private(set) var lastChange: PixelRect?

    private var last: PixelPoint
    /// The brushes keep their own record of the stroke (see BrushStroke).
    private var brush: BrushStroke?
    /// The picture without the badge being placed, so dragging can move it.
    private var beforeStep: Bitmap?

    /// `pressure` is Apple Pencil force, 1 for normal; only brushes use it.
    public init(tool: Tool, button: PointerButton, settings: ToolSettings, at point: PixelPoint, pressure: Double = 1,
                on bitmap: inout Bitmap) {
        precondition(!tool.isShape && !tool.isSelection && tool != .text && tool != .magnifier,
                     "Shapes, selections, text and the magnifier are handled elsewhere")
        self.tool = tool
        self.button = button
        self.settings = settings
        last = point
        lastChange = reach(from: point, to: point)

        switch tool {
        case .brush:
            brush = BrushStroke(kind: settings.brushKind, color: settings.color(for: button), size: settings.lineWidth,
                                smooth: settings.smoothEdges, pressureSensitive: settings.pressureSensitive,
                                original: bitmap, start: point)
            brush!.add(point, pressure: pressure, to: &bitmap)
        case .fill:
            bitmap.floodFill(from: point, with: settings.color(for: button))
            lastChange = nil
        case .pickColor:
            pickedColor = bitmap[point]
        case .step:
            beforeStep = bitmap
            lastChange = drawStep(at: point, on: &bitmap)
        default:
            draw(from: point, to: point, on: &bitmap)
        }
    }

    public mutating func move(to point: PixelPoint, pressure: Double = 1, on bitmap: inout Bitmap) {
        lastChange = reach(from: last, to: point)
        switch tool {
        case .brush:
            brush?.add(point, pressure: pressure, to: &bitmap)
        case .pencil, .eraser:
            guard point != last else { return }
            draw(from: last, to: point, on: &bitmap)
        case .pickColor:
            if let color = bitmap[point] { pickedColor = color }
        case .step:
            guard point != last, let beforeStep else { return }
            let old = PixelRect(last, last).expanded(by: Bitmap.stepReach(diameter: settings.stepSize))
            bitmap.restore(old, from: beforeStep)
            lastChange = old.union(drawStep(at: point, on: &bitmap))
        default:
            break
        }
        last = point
    }

    private func drawStep(at point: PixelPoint, on bitmap: inout Bitmap) -> PixelRect {
        bitmap.drawStep(settings.stepNumber, at: point, diameter: settings.stepSize, color: settings.color(for: button),
                        smooth: settings.smoothEdges)
    }

    /// The area a move from `a` to `b` can paint: the segment plus the tool's size.
    private func reach(from a: PixelPoint, to b: PixelPoint) -> PixelRect {
        let size: Int
        switch tool {
        case .pencil: size = settings.pencilSize
        case .eraser: size = settings.eraserSize
        case .brush: size = Int(settings.brushKind.width(for: settings.lineWidth).rounded(.up))
        default: size = 1
        }
        return PixelRect(a, b).expanded(by: size + 2)
    }

    private func draw(from a: PixelPoint, to b: PixelPoint, on bitmap: inout Bitmap) {
        switch tool {
        case .pencil:
            bitmap.drawLine(from: a, to: b, color: settings.color(for: button), width: settings.pencilSize, squarePen: true)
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
        default:
            break
        }
    }
}
