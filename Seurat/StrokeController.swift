import SeuratEngine
import Foundation

/// The single input path for drawing. Mouse, trackpad, finger and Apple Pencil all
/// arrive here as pixel coordinates plus a button and the Shift state, so tool
/// behaviour is identical on every device. The tools themselves live in the engine.
final class StrokeController {
    var document: SeuratDocument
    var paint: PaintState
    weak var undoManager: UndoManager?

    private var stroke: Stroke?
    private var bitmapBeforeStroke: Bitmap?

    init(document: SeuratDocument, paint: PaintState) {
        self.document = document
        self.paint = paint
    }

    func begin(at point: PixelPoint, button: PointerButton) {
        guard stroke == nil else { return }
        bitmapBeforeStroke = document.bitmap
        let tool = paint.tool, settings = paint.settings
        document.edit { bitmap in
            stroke = Stroke(tool: tool, button: button, settings: settings, at: point, on: &bitmap)
        }
    }

    func move(to point: PixelPoint, constrained: Bool) {
        guard stroke != nil else { return }
        document.edit { bitmap in
            stroke!.move(to: point, constrained: constrained, on: &bitmap)
        }
    }

    func end() {
        guard let stroke, let before = bitmapBeforeStroke else { return }
        if let picked = stroke.pickedColor {
            paint.applyPicked(picked, for: stroke.button)
        } else if before != document.bitmap {
            document.registerUndo(restoring: before, actionName: stroke.tool.name, undoManager: undoManager)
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
        stroke = nil
        bitmapBeforeStroke = nil
    }
}

extension PixelPoint {
    /// The pixel containing a point in canvas coordinates, where 1 point = 1 pixel.
    init(_ point: CGPoint) {
        self.init(x: Int(point.x.rounded(.down)), y: Int(point.y.rounded(.down)))
    }
}
