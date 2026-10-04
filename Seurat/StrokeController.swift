import SeuratEngine
import Foundation

/// Turns pointer input (mouse, finger or Apple Pencil) into drawing on the document.
/// Both platform canvas views feed it pixel coordinates, so tool behaviour lives in
/// one place. For now the only tool is a one-pixel pencil.
final class StrokeController {
    var document: SeuratDocument
    weak var undoManager: UndoManager?
    var color: Color32 = .black

    private var lastPoint: PixelPoint?
    private var bitmapBeforeStroke: Bitmap?

    init(document: SeuratDocument) {
        self.document = document
    }

    func begin(at point: PixelPoint) {
        bitmapBeforeStroke = document.bitmap
        lastPoint = point
        document.edit { $0.setPixel(point, to: color) }
    }

    func move(to point: PixelPoint) {
        guard let lastPoint, point != lastPoint else { return }
        document.edit { $0.drawLine(from: lastPoint, to: point, color: color) }
        self.lastPoint = point
    }

    func end() {
        guard let before = bitmapBeforeStroke else { return }
        if before != document.bitmap {
            document.registerUndo(restoring: before, actionName: "Pencil", undoManager: undoManager)
        }
        reset()
    }

    /// Abandons the stroke, e.g. when a second finger turns a touch into a pan.
    func cancel() {
        if let before = bitmapBeforeStroke {
            document.edit { $0 = before }
        }
        reset()
    }

    private func reset() {
        lastPoint = nil
        bitmapBeforeStroke = nil
    }
}

extension PixelPoint {
    /// The pixel containing a point in canvas coordinates, where 1 point = 1 pixel.
    init(_ point: CGPoint) {
        self.init(x: Int(point.x.rounded(.down)), y: Int(point.y.rounded(.down)))
    }
}
