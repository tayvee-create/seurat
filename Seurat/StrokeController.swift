import Combine
import Foundation
import SeuratEngine

/// The single input path for drawing. Mouse, trackpad, finger and Apple Pencil all
/// arrive here as pixel coordinates plus a button and the Shift state, so tool
/// behaviour is identical on every device. The tools themselves live in the engine:
/// freehand tools run a Stroke; shape tools run a ShapeSession, which stays live
/// (movable, resizable, restylable) until it's committed.
final class StrokeController {
    var document: SeuratDocument
    var paint: PaintState {
        didSet { if paint !== oldValue { observePaint() } }
    }
    weak var undoManager: UndoManager? {
        didSet { if undoManager !== oldValue { observeUndo() } }
    }
    /// Called whenever the live shape's selection box or handles change.
    var onOverlayChange: (() -> Void)?

    private var stroke: Stroke?
    private var bitmapBeforeStroke: Bitmap?
    private(set) var shapeSession: ShapeSession?
    /// Whether the live shape's undo step has been recorded yet. It's recorded once
    /// the shape is first drawn; moving and restyling it afterwards are part of the
    /// same step, so ⌘Z takes the whole shape away.
    private var shapeUndoRegistered = false
    private var paintObservers: [AnyCancellable] = []
    private var undoObservers: [AnyCancellable] = []

    init(document: SeuratDocument, paint: PaintState) {
        self.document = document
        self.paint = paint
        observePaint()
    }

    // MARK: Pointer input

    /// `clickCount` is 2 for a double-click (it closes a polygon). `tolerance` is how
    /// many image pixels a press may miss a shape's handle by, which depends on zoom.
    func begin(at point: PixelPoint, button: PointerButton, clickCount: Int = 1, tolerance: Double = 3) {
        if var session = shapeSession {
            if session.press(at: point, clickCount: clickCount, tolerance: tolerance) == .handled {
                shapeSession = session
                renderShape()
                return
            }
            commitShape()
        }
        guard stroke == nil else { return }
        let tool = paint.tool, settings = paint.settings
        if tool.isShape {
            shapeSession = ShapeSession(tool: tool, button: button, at: point, original: document.bitmap)
            shapeUndoRegistered = false
            renderShape()
            return
        }
        bitmapBeforeStroke = document.bitmap
        document.edit { bitmap in
            stroke = Stroke(tool: tool, button: button, settings: settings, at: point, on: &bitmap)
        }
    }

    func move(to point: PixelPoint, constrained: Bool) {
        if var session = shapeSession {
            guard session.isDragging else { return }
            session.drag(to: point, constrained: constrained)
            shapeSession = session
            renderShape()
            return
        }
        guard stroke != nil else { return }
        document.edit { bitmap in
            stroke!.move(to: point, on: &bitmap)
        }
    }

    func end() {
        if var session = shapeSession {
            let wasCreating = session.phase == .drawing
            session.release()
            if wasCreating, session.isEmpty {
                // A click without a drag: nothing to keep.
                discardShape(session)
                return
            }
            shapeSession = session
            if session.phase == .editing, !shapeUndoRegistered {
                registerShapeUndo(session)
            }
            onOverlayChange?()
            return
        }
        guard let stroke, let before = bitmapBeforeStroke else { return }
        if let picked = stroke.pickedColor {
            paint.applyPicked(picked, for: stroke.button)
        } else if before != document.bitmap {
            document.registerUndo(restoring: before, actionName: stroke.tool.name, undoManager: undoManager)
        }
        self.stroke = nil
        bitmapBeforeStroke = nil
    }

    /// Abandons the current drag, e.g. when a second finger turns a touch into a pan.
    func cancel() {
        if var session = shapeSession {
            if session.phase == .drawing {
                discardShape(session)
            } else {
                session.release()
                shapeSession = session
                onOverlayChange?()
            }
            return
        }
        if let before = bitmapBeforeStroke {
            document.edit { $0 = before }
        }
        stroke = nil
        bitmapBeforeStroke = nil
    }

    // MARK: Live shape

    /// Stamps the live shape onto the picture: it's already drawn there, so this just
    /// ends editing. Clicking elsewhere, switching tool, Return and Escape all do this.
    func commitShape() {
        guard let session = shapeSession else { return }
        if !shapeUndoRegistered {
            registerShapeUndo(session)
        }
        shapeSession = nil
        onOverlayChange?()
    }

    /// Removes the live shape (the Delete key).
    func deleteShape() {
        guard let session = shapeSession else { return }
        discardShape(session)
    }

    private func discardShape(_ session: ShapeSession) {
        document.edit { $0 = session.original }
        shapeSession = nil
        onOverlayChange?()
    }

    private func registerShapeUndo(_ session: ShapeSession) {
        document.registerUndo(restoring: session.original, actionName: session.tool.name, undoManager: undoManager)
        shapeUndoRegistered = true
    }

    private func renderShape(with settings: ToolSettings? = nil) {
        guard let session = shapeSession else { return }
        let settings = settings ?? paint.settings
        document.edit { $0 = session.rendered(with: settings) }
        onOverlayChange?()
    }

    // MARK: Observing

    private func observePaint() {
        paintObservers = [
            // Picking another tool stamps the live shape.
            paint.$tool.sink { [weak self] tool in
                guard let self, let session = shapeSession, tool != session.tool else { return }
                commitShape()
            },
            // Colour, size, outline/fill and smoothing restyle it. @Published sends
            // the new value before storing it, so pass it on rather than re-reading.
            paint.$settings.sink { [weak self] settings in
                self?.renderShape(with: settings)
            },
        ]
    }

    private func observeUndo() {
        let center = NotificationCenter.default
        // Undo or redo replaces the picture, so the live shape (whose step is the
        // one being undone) simply stops being live.
        undoObservers = [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange].map { name in
            center.publisher(for: name, object: undoManager).sink { [weak self] _ in
                guard let self, shapeSession != nil else { return }
                shapeSession = nil
                onOverlayChange?()
            }
        }
    }
}

extension PixelPoint {
    /// The pixel containing a point in canvas coordinates, where 1 point = 1 pixel.
    init(_ point: CGPoint) {
        self.init(x: Int(point.x.rounded(.down)), y: Int(point.y.rounded(.down)))
    }
}
