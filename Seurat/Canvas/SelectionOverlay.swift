import QuartzCore

/// The dashed box and square handles drawn over a live shape. They're layers on top
/// of the canvas, in image coordinates, with line widths and handle sizes divided by
/// the zoom so they stay the same size on screen at any magnification.
final class SelectionOverlay {
    private let boxBackground = CAShapeLayer()
    private let boxDashes = CAShapeLayer()
    private let handleSquares = CAShapeLayer()

    /// Screen points.
    private static let handleSize: CGFloat = 7
    private static let dash: [CGFloat] = [4, 3]

    init(in parent: CALayer) {
        for layer in [boxBackground, boxDashes, handleSquares] {
            layer.fillColor = nil
            layer.zPosition = 1
            layer.actions = ["path": NSNull(), "lineWidth": NSNull(), "contentsScale": NSNull()]
            parent.addSublayer(layer)
        }
        boxBackground.strokeColor = CGColor(gray: 1, alpha: 1)
        boxDashes.strokeColor = CGColor(red: 0.1, green: 0.35, blue: 0.8, alpha: 1)
        handleSquares.fillColor = CGColor(gray: 1, alpha: 1)
        handleSquares.strokeColor = CGColor(gray: 0.25, alpha: 1)
    }

    func update(box: CGRect?, handles: [CGPoint], zoom: CGFloat, screenScale: CGFloat) {
        let zoom = max(zoom, 0.01)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let boxPath = box.map { CGPath(rect: $0, transform: nil) }
        boxBackground.path = boxPath
        boxDashes.path = boxPath
        boxBackground.lineWidth = 1 / zoom
        boxDashes.lineWidth = 1 / zoom
        boxDashes.lineDashPattern = Self.dash.map { NSNumber(value: Double($0 / zoom)) }

        let size = Self.handleSize / zoom
        let squares = CGMutablePath()
        for point in handles {
            squares.addRect(CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))
        }
        handleSquares.path = handles.isEmpty ? nil : squares
        handleSquares.lineWidth = 1 / zoom

        // Render the vector paths at the zoomed resolution so they stay crisp.
        for layer in [boxBackground, boxDashes, handleSquares] {
            if let bounds = layer.superlayer?.bounds { layer.frame = bounds }
            layer.contentsScale = screenScale * max(zoom, 1)
        }
        CATransaction.commit()
    }
}
