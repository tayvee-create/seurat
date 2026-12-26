import QuartzCore
import SeuratEngine

/// The dashed box and square handles drawn over a live shape. They're layers on top
/// of the canvas, in image coordinates, with line widths and handle sizes divided by
/// the zoom so they stay the same size on screen at any magnification.
final class SelectionOverlay {
    private let boxBackground = CAShapeLayer()
    private let boxDashes = CAShapeLayer()
    private let handleSquares = CAShapeLayer()
    private let pathBackground = CAShapeLayer()
    private let pathDashes = CAShapeLayer()
    /// The brush-size outline under a hovering pointer: dark over light, so it shows
    /// on any colour.
    private let cursorLight = CAShapeLayer()
    private let cursorDark = CAShapeLayer()
    /// The ring and cross where Clone is copying from.
    private let spotLight = CAShapeLayer()
    private let spotDark = CAShapeLayer()
    /// The canvas size handles just outside the picture's right and bottom edges.
    private let canvasHandles = CAShapeLayer()
    /// Gridlines over the picture (View › Gridlines).
    private let grid = CAShapeLayer()
    private var gridKey: (size: CGSize, step: Int)?
    /// The wash over what Erase Object is going to erase.
    private let marks = CALayer()

    /// Screen points.
    private static let handleSize: CGFloat = 7
    private static let dash: [CGFloat] = [4, 3]

    init(in parent: CALayer) {
        for layer in [boxBackground, boxDashes, pathBackground, pathDashes, handleSquares] {
            layer.fillColor = nil
            layer.zPosition = 1
            layer.actions = ["path": NSNull(), "lineWidth": NSNull(), "contentsScale": NSNull()]
            parent.addSublayer(layer)
        }
        marks.zPosition = 0.4
        marks.magnificationFilter = .nearest
        marks.isHidden = true
        marks.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
        parent.addSublayer(marks)
        boxBackground.strokeColor = CGColor(gray: 1, alpha: 1)
        boxDashes.strokeColor = CGColor(red: 0.1, green: 0.35, blue: 0.8, alpha: 1)
        pathBackground.strokeColor = boxBackground.strokeColor
        pathDashes.strokeColor = boxDashes.strokeColor
        for layer in [cursorLight, cursorDark, spotLight, spotDark] {
            layer.fillColor = nil
            layer.zPosition = 2
            layer.actions = ["path": NSNull(), "lineWidth": NSNull(), "contentsScale": NSNull()]
            parent.addSublayer(layer)
        }
        cursorLight.strokeColor = CGColor(gray: 1, alpha: 0.9)
        cursorDark.strokeColor = CGColor(gray: 0.1, alpha: 0.9)
        spotLight.strokeColor = cursorLight.strokeColor
        spotDark.strokeColor = boxDashes.strokeColor
        for layer in [canvasHandles, grid] {
            layer.actions = ["path": NSNull(), "lineWidth": NSNull(), "contentsScale": NSNull()]
            parent.addSublayer(layer)
        }
        canvasHandles.zPosition = 1
        canvasHandles.fillColor = CGColor(gray: 1, alpha: 1)
        canvasHandles.strokeColor = CGColor(gray: 0.35, alpha: 1)
        grid.zPosition = 0.5
        grid.fillColor = nil
        grid.strokeColor = CGColor(gray: 0.5, alpha: 0.45)
        handleSquares.fillColor = CGColor(gray: 1, alpha: 1)
        handleSquares.strokeColor = CGColor(gray: 0.25, alpha: 1)
    }

    /// `path` is a free-form selection outline being drawn, through pixel centres.
    func update(box: CGRect?, handles: [CGPoint], path: [CGPoint] = [], zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let boxPath = box.map { CGPath(rect: $0, transform: nil) }
        boxBackground.path = boxPath
        boxDashes.path = boxPath
        boxBackground.lineWidth = 1 / zoom
        boxDashes.lineWidth = 1 / zoom
        boxDashes.lineDashPattern = Self.dash.map { NSNumber(value: Double($0 / zoom)) }

        let outline = CGMutablePath()
        if path.count > 1 { outline.addLines(between: path) }
        pathBackground.path = path.count > 1 ? outline : nil
        pathDashes.path = pathBackground.path
        pathBackground.lineWidth = 1 / zoom
        pathDashes.lineWidth = 1 / zoom
        pathDashes.lineDashPattern = boxDashes.lineDashPattern

        let size = Self.handleSize / zoom
        let squares = CGMutablePath()
        for point in handles {
            squares.addRect(CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))
        }
        handleSquares.path = handles.isEmpty ? nil : squares
        handleSquares.lineWidth = 1 / zoom

        // Render the vector paths at the zoomed resolution so they stay crisp.
        for layer in [boxBackground, boxDashes, pathBackground, pathDashes, handleSquares] {
            if let bounds = layer.superlayer?.bounds { layer.frame = bounds }
            layer.contentsScale = screenScale * max(zoom, 1)
        }
        CATransaction.commit()
    }

    /// Shows the canvas size handles for a picture of `size`, or hides them.
    func updateCanvasHandles(size: CGSize?, zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let size {
            let side = Self.canvasHandleSize / zoom, offset = side / 2 + 0.5 / zoom
            let squares = CGMutablePath()
            for centre in [CGPoint(x: size.width + offset, y: size.height / 2),
                           CGPoint(x: size.width / 2, y: size.height + offset),
                           CGPoint(x: size.width + offset, y: size.height + offset)] {
                squares.addRect(CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side))
            }
            canvasHandles.path = squares
        } else {
            canvasHandles.path = nil
        }
        canvasHandles.lineWidth = 1 / zoom
        if let bounds = canvasHandles.superlayer?.bounds { canvasHandles.frame = bounds }
        canvasHandles.contentsScale = screenScale * max(zoom, 1)
        CATransaction.commit()
    }

    /// Screen points: small enough to fit in the margin around the picture.
    private static let canvasHandleSize: CGFloat = 5

    /// Draws gridlines over a picture of `size` (nil hides them): a line between
    /// every pixel when zoomed right in, and fewer, evenly spaced ones further out.
    func updateGrid(size: CGSize?, zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        grid.lineWidth = 1 / zoom
        grid.contentsScale = screenScale * max(zoom, 1)
        if let bounds = grid.superlayer?.bounds { grid.frame = bounds }
        guard let size else {
            grid.path = nil
            gridKey = nil
            return
        }
        let step = GridSpacing.step(forZoom: zoom)
        if let key = gridKey, key.size == size, key.step == step { return }
        gridKey = (size, step)
        let path = CGMutablePath()
        for x in stride(from: step, to: Int(size.width), by: step) {
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: CGFloat(x), y: size.height))
        }
        for y in stride(from: step, to: Int(size.height), by: step) {
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: CGFloat(y)))
        }
        grid.path = path
    }

    /// Shows what's marked for erasing in red, or hides it.
    func updateMarks(_ objects: ObjectMarks?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let objects, let bounds = objects.bounds,
              let wash = objects.highlight(Color32(red: 255, green: 45, blue: 85), opacity: 0.55) else {
            marks.isHidden = true
            marks.contents = nil
            return
        }
        marks.contents = wash.makeCGImage()
        marks.frame = bounds.edges
        marks.isHidden = false
    }

    /// Shows `outline` (in image coordinates) as the pointer preview, or hides it.
    func updateCursor(_ outline: CGPath?, zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cursorLight.path = outline
        cursorDark.path = outline
        cursorLight.lineWidth = 2 / zoom
        cursorDark.lineWidth = 1 / zoom
        for layer in [cursorLight, cursorDark] {
            if let bounds = layer.superlayer?.bounds { layer.frame = bounds }
            layer.contentsScale = screenScale * max(zoom, 1)
        }
        CATransaction.commit()
    }

    /// Marks the spot Clone is copying from: a cross that stays the same size on
    /// screen, in a ring the size of the brush. Nil hides it.
    func updateCloneSpot(_ spot: CGPoint?, brush: CGFloat, zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let path = spot.map { spot in
            let arm = 6 / zoom, path = CGMutablePath()
            path.addEllipse(in: CGRect(x: spot.x - brush / 2, y: spot.y - brush / 2, width: brush, height: brush))
            path.move(to: CGPoint(x: spot.x - arm, y: spot.y))
            path.addLine(to: CGPoint(x: spot.x + arm, y: spot.y))
            path.move(to: CGPoint(x: spot.x, y: spot.y - arm))
            path.addLine(to: CGPoint(x: spot.x, y: spot.y + arm))
            return path
        }
        spotLight.lineWidth = 3.5 / zoom
        spotDark.lineWidth = 1.5 / zoom
        for layer in [spotLight, spotDark] {
            layer.path = path
            if let bounds = layer.superlayer?.bounds { layer.frame = bounds }
            layer.contentsScale = screenScale * max(zoom, 1)
        }
    }
}

/// How far apart gridlines and ruler ticks are, in image pixels, at a zoom.
enum GridSpacing {
    private static let steps = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000]

    /// Gridlines at least 8 screen points apart.
    static func step(forZoom zoom: CGFloat) -> Int {
        steps.first { CGFloat($0) * zoom >= 8 } ?? steps.last!
    }

    /// Ruler ticks at least `minimum` screen points apart.
    static func step(forZoom zoom: CGFloat, minimum: CGFloat) -> Int {
        steps.first { CGFloat($0) * zoom >= minimum } ?? steps.last!
    }
}
