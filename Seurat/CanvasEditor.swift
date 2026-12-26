import Combine
import CoreGraphics
import Foundation
#if os(macOS)
import AppKit
#endif
import SeuratEngine

/// Everything that edits the picture, for one window. Pointer input (mouse,
/// trackpad, finger, Apple Pencil) arrives as pixel coordinates plus a button and
/// the Shift state, so tools behave identically on every device; the ribbon, menus
/// and keyboard shortcuts call the commands (copy, paste, crop, rotate…).
///
/// The tools themselves live in the engine: freehand tools run a Stroke; shapes run
/// a ShapeSession and selections a SelectionSession, both of which stay live
/// (movable, resizable) until they're committed.
final class CanvasEditor: ObservableObject {
    let document: SeuratDocument
    var paint: PaintState! {
        didSet { if paint !== oldValue { observePaint() } }
    }
    weak var undoManager: UndoManager? {
        didSet { if undoManager !== oldValue { observeUndo() } }
    }
    weak var status: StatusModel?
    /// Called whenever the live shape's or selection's outline and handles change.
    var onOverlayChange: (() -> Void)?
    /// Called when the text box appears, moves, changes or goes away.
    var onTextBoxChange: (() -> Void)?
    /// Zooms one step in (or out) keeping `point` in view: the Magnifier.
    var onZoom: ((_ zoomIn: Bool, _ point: PixelPoint) -> Void)?
    /// The top-left of the visible part of the picture, where Paste puts things.
    var visibleOrigin: () -> PixelPoint = { PixelPoint(x: 0, y: 0) }

    /// Whether there's a selection for Cut, Copy, Crop and Delete to act on.
    @Published private(set) var hasSelection = false
    /// True while the subject finder is working.
    @Published private(set) var isFindingSubject = false
    /// Set when the subject finder couldn't help, for an alert.
    @Published var subjectProblem: String?
    /// Copy Text is reading the picture.
    @Published private(set) var isFindingText = false
    /// What Copy Text found, shown for copying; "" when there was none.
    @Published var foundText: String?

    /// Whether Erase Object has anything marked to erase.
    @Published private(set) var hasMarks = false
    /// The object finder is working on a click.
    @Published private(set) var isPickingObject = false
    /// Erase Object is filling in behind what's marked.
    @Published private(set) var isErasing = false
    /// Set when Erase Object couldn't do what was asked, for an alert.
    @Published var eraseProblem: String?
    /// What Erase Object is going to erase. Not part of the picture, so marking
    /// isn't an undo step.
    private(set) var marks: ObjectMarks? {
        didSet {
            let marked = marks.map { !$0.isEmpty } ?? false
            if hasMarks != marked { hasMarks = marked }
            onMarksChange?()
        }
    }
    /// Called whenever the marks change, to redraw their highlight.
    var onMarksChange: (() -> Void)?
    /// A press with Erase Object: a click picks an object, a drag brushes over it.
    private var marking: (start: PixelPoint, last: PixelPoint, isDrag: Bool, button: PointerButton, slop: Double, before: ObjectMarks)?
    /// Clicks the object finder hasn't answered yet.
    private var picksWaiting = 0
    /// Goes up when the marks are cleared, so a late answer to an earlier click
    /// doesn't mark anything.
    private var marksRound = 0

    /// Where the Clone tool copies from.
    struct CloneSource: Equatable {
        /// The spot that was picked.
        var point: PixelPoint
        /// From the brush to what it copies, set by the first stroke. Later strokes
        /// keep it, so letting go part way through doesn't spoil the copy.
        var offset: PixelPoint?
        /// How many strokes have used that offset and not been undone.
        var strokes = 0
    }
    @Published private(set) var cloneSource: CloneSource? {
        didSet { if cloneSource != oldValue { onOverlayChange?() } }
    }
    /// The source's spot is being picked: dragging adjusts it until it's let go.
    private var isPickingCloneSource = false
    /// The source before the current press, to go back to if the press is abandoned.
    private var cloneSourceBefore: CloneSource?

    private var stroke: Stroke?
    private var bitmapBeforeStroke: Bitmap?
    private(set) var shapeSession: ShapeSession? {
        didSet { liveChanged() }
    }
    private(set) var selectionSession: SelectionSession? {
        didSet { liveChanged() }
    }
    /// Whether the live shape's or selection's undo step has been recorded yet. It's
    /// recorded once it first changes the picture; moving and restyling it afterwards
    /// are part of the same step, so ⌘Z takes the whole thing away.
    private var liveUndoRegistered = false
    /// The live item's undo step, kept whole until it's committed and then compacted.
    private var liveUndoRecord: UndoRecord?

    /// The Text tool's box while text is being typed, and the box being dragged out.
    private(set) var textBox: TextBox? {
        didSet { onTextBoxChange?(); liveChanged() }
    }
    private var textDrag: (start: PixelPoint, rect: PixelRect)?
    /// A canvas edge handle being dragged, and the size it would make the picture.
    private var canvasDrag: (handle: CanvasHandle, size: PixelSize)?
    private var paintObservers: [AnyCancellable] = []
    private var undoObservers: [AnyCancellable] = []

    init(document: SeuratDocument) {
        self.document = document
    }

    // MARK: Pointer input

    /// `clickCount` is 2 for a double-click (it closes a polygon). `tolerance` is how
    /// many image pixels a press may miss a handle by, which depends on zoom.
    /// `pressure` is Apple Pencil force (1 for an ordinary press), used by brushes.
    /// `picksSource` is Option held down: with Clone, it picks where to copy from.
    func begin(at point: PixelPoint, button: PointerButton, clickCount: Int = 1, tolerance: Double = 3, pressure: Double = 1,
               picksSource: Bool = false) {
        // Clicks inside the text box go to the text view, so this is a click outside.
        if textBox != nil {
            commitText()
            return
        }
        if let handle = canvasHandle(at: point, tolerance: tolerance) {
            commitLive()
            canvasDrag = (handle, PixelSize(width: document.bitmap.width, height: document.bitmap.height))
            return
        }
        if var session = shapeSession {
            if session.press(at: point, clickCount: clickCount, tolerance: tolerance) == .handled {
                shapeSession = session
                renderLive()
                return
            }
            commitLive()
        }
        if var session = selectionSession {
            // Right-click (or Control-click) deselects: the selection, such as a
            // picture dragged in or pasted, is set down where it is, and the click
            // does nothing else.
            if button == .secondary {
                commitLive()
                return
            }
            if session.press(at: point, tolerance: tolerance) == .handled {
                selectionSession = session
                return
            }
            commitLive()
        }
        guard stroke == nil else { return }
        let tool = paint.tool, settings = paint.settings
        if tool == .magnifier {
            // Click to zoom in, right-click to zoom out, as in Paint.
            onZoom?(button == .primary, point)
            return
        }
        // The Hand only moves the view, which the canvas view does itself.
        if tool == .hand { return }
        if tool == .eraseObject {
            guard !isErasing else { return }
            let marks = marks ?? ObjectMarks(width: document.bitmap.width, height: document.bitmap.height)
            marking = (point, point, false, button, tolerance, marks)
            return
        }
        var cloneOffset = PixelPoint(x: 0, y: 0)
        if tool == .clone {
            cloneSourceBefore = cloneSource
            guard var source = cloneSource, button == .primary, !picksSource else {
                guard document.bitmap.contains(point) else { return }
                cloneSource = CloneSource(point: point)
                isPickingCloneSource = true
                return
            }
            cloneOffset = source.offset ?? PixelPoint(x: source.point.x - point.x, y: source.point.y - point.y)
            source.offset = cloneOffset
            cloneSource = source
        }
        if tool == .text {
            textDrag = (point, PixelRect(point, point))
            onOverlayChange?()
            return
        }
        if tool.isSelection {
            selectionSession = SelectionSession(mode: tool == .select ? .rectangle : .freeForm, at: point,
                                                original: document.bitmap, fillColor: settings.background)
            liveUndoRegistered = false
            return
        }
        if tool.isShape {
            shapeSession = ShapeSession(tool: tool, button: button, at: point, original: document.bitmap)
            liveUndoRegistered = false
            renderLive()
            return
        }
        bitmapBeforeStroke = document.bitmap
        document.edit(changing: { bitmap in
            stroke = Stroke(tool: tool, button: button, settings: settings, at: point, pressure: pressure,
                            cloneOffset: cloneOffset, on: &bitmap)
            return stroke!.lastChange
        })
    }

    func move(to point: PixelPoint, constrained: Bool, pressure: Double = 1) {
        if let drag = canvasDrag {
            let bitmap = document.bitmap
            let size = PixelSize(width: drag.handle.movesRight ? min(max(point.x, 1), Self.maximumSide) : bitmap.width,
                                 height: drag.handle.movesBottom ? min(max(point.y, 1), Self.maximumSide) : bitmap.height)
            canvasDrag = (drag.handle, size)
            status?.liveSize = size
            onOverlayChange?()
            return
        }
        if var press = marking {
            // A click with a slightly unsteady hand is still a click.
            guard press.isDrag || hypot(Double(point.x - press.start.x), Double(point.y - press.start.y)) > press.slop else { return }
            if marks == nil { marks = press.before }
            marks?.paint(from: press.last, to: point, size: paint.settings.markSize, marking: press.button == .primary)
            press.isDrag = true
            press.last = point
            marking = press
            return
        }
        if isPickingCloneSource {
            if document.bitmap.contains(point) { cloneSource = CloneSource(point: point) }
            return
        }
        if let drag = textDrag {
            textDrag = (drag.start, PixelRect(drag.start, point))
            onOverlayChange?()
            return
        }
        if var session = shapeSession {
            guard session.isDragging else { return }
            session.drag(to: point, constrained: constrained)
            shapeSession = session
            renderLive()
            return
        }
        if var session = selectionSession {
            guard session.isDragging else { return }
            session.drag(to: point, constrained: constrained)
            selectionSession = session
            renderLive()
            return
        }
        guard stroke != nil else { return }
        document.edit(changing: { bitmap in
            stroke!.move(to: point, pressure: pressure, on: &bitmap)
            return stroke!.lastChange
        })
    }

    func end() {
        if let drag = canvasDrag {
            canvasDrag = nil
            status?.liveSize = nil
            onOverlayChange?()
            setCanvasSize(drag.size)
            return
        }
        if let press = marking {
            marking = nil
            if !press.isDrag { clickedToMark(at: press.start, button: press.button, before: press.before) }
            return
        }
        if isPickingCloneSource {
            isPickingCloneSource = false
            return
        }
        if let drag = textDrag {
            textDrag = nil
            // A click makes a box wide enough for a few words.
            let rect = drag.rect.width < 8 && drag.rect.height < 8
                ? PixelRect(origin: drag.start, width: 200, height: 1) : drag.rect
            textBox = TextBox(origin: PixelPoint(x: rect.minX, y: rect.minY), width: rect.width, minHeight: rect.height)
            return
        }
        if var session = shapeSession {
            let wasCreating = session.phase == .drawing
            session.release()
            if wasCreating, session.isEmpty {
                // A click without a drag: nothing to keep.
                discardLive()
                return
            }
            shapeSession = session
            if session.phase == .editing { registerLiveUndo() }
            return
        }
        if var session = selectionSession {
            let wasDrawing = session.phase == .drawing
            session.release()
            if wasDrawing, session.isEmpty {
                selectionSession = nil
                return
            }
            selectionSession = session
            if session.isModified { registerLiveUndo() }
            return
        }
        guard let stroke, let before = bitmapBeforeStroke else { return }
        if let picked = stroke.pickedColor {
            paint.applyPicked(picked, for: stroke.button)
        } else if before != document.bitmap {
            document.registerUndo(restoring: before, actionName: stroke.tool.name, undoManager: undoManager)
            if stroke.tool == .clone { cloneSource?.strokes += 1 }
        }
        self.stroke = nil
        bitmapBeforeStroke = nil
    }

    /// Abandons the current drag, e.g. when a second finger turns a touch into a pan.
    func cancel() {
        if canvasDrag != nil {
            canvasDrag = nil
            status?.liveSize = nil
            onOverlayChange?()
            return
        }
        if let press = marking {
            if press.isDrag { marks = press.before }
            marking = nil
            return
        }
        if var session = shapeSession {
            if session.phase == .drawing {
                discardLive()
            } else {
                session.release()
                shapeSession = session
            }
            return
        }
        if var session = selectionSession {
            if session.phase == .drawing {
                selectionSession = nil
            } else {
                session.release()
                selectionSession = session
            }
            return
        }
        if isPickingCloneSource || stroke?.tool == .clone {
            isPickingCloneSource = false
            cloneSource = cloneSourceBefore
        }
        if let before = bitmapBeforeStroke {
            document.edit { $0 = before }
        }
        stroke = nil
        bitmapBeforeStroke = nil
    }

    // MARK: Live shape or selection

    var hasLiveItem: Bool { shapeSession != nil || selectionSession != nil || textBox != nil }

    /// Stamps the live shape or selection onto the picture: it's already drawn there,
    /// so this just ends editing. Clicking elsewhere, switching tool, Return and
    /// Escape all do this.
    func commitLive() {
        commitText()
        guard hasLiveItem else { return }
        if shapeSession != nil || selectionSession?.isModified == true {
            registerLiveUndo()
        }
        // The picture is final now, so the undo step only needs what changed.
        liveUndoRecord?.compact(against: document.bitmap)
        liveUndoRecord = nil
        shapeSession = nil
        selectionSession = nil
    }

    /// Removes the live shape, or deletes the selected pixels (the Delete key).
    func deleteLive() {
        if shapeSession != nil {
            discardLive()
        } else if var session = selectionSession {
            let result = session.deleted()
            document.edit { $0 = result }
            selectionSession = session
            registerLiveUndo()
            selectionSession = nil
            liveUndoRecord?.compact(against: document.bitmap)
            liveUndoRecord = nil
        }
    }

    private func discardLive() {
        if let session = shapeSession {
            document.edit { $0 = session.original }
        }
        shapeSession = nil
        liveUndoRecord?.compact(against: document.bitmap)
        liveUndoRecord = nil
    }

    private func registerLiveUndo() {
        guard !liveUndoRegistered else { return }
        if let session = shapeSession {
            liveUndoRecord = document.registerUndo(restoring: session.original, actionName: session.tool.name,
                                                   undoManager: undoManager, compactNow: false)
        } else if let session = selectionSession {
            liveUndoRecord = document.registerUndo(restoring: session.original, actionName: "Selection",
                                                   undoManager: undoManager, compactNow: false)
        } else {
            return
        }
        liveUndoRegistered = true
    }

    /// Redraws the picture with the live shape or selection as it now stands.
    private func renderLive(with settings: ToolSettings? = nil) {
        let settings = settings ?? paint.settings
        // Each session puts back and redraws only the area it covers.
        if shapeSession != nil {
            document.edit(changing: { shapeSession!.render(onto: &$0, settings: settings) })
        } else if selectionSession?.isModified == true {
            document.edit(changing: { selectionSession!.render(onto: &$0, settings: settings) })
        }
    }

    /// What to draw over the canvas: the dashed box, handles, and a free-form outline
    /// while it's being drawn.
    var overlayGeometry: (box: CGRect?, handles: [CGPoint], path: [CGPoint]) {
        if let session = shapeSession {
            return (session.selectionBox, session.handles, [])
        }
        if let session = selectionSession {
            return (session.marquee, session.handles, session.lassoPath)
        }
        if let drag = textDrag {
            return (drag.rect.edges, [], [])
        }
        if let drag = canvasDrag {
            return (CGRect(x: 0, y: 0, width: drag.size.width, height: drag.size.height), [], [])
        }
        if let rect = textBoxRect {
            return (rect.edges.insetBy(dx: -1, dy: -1), [], [])
        }
        return (nil, [], [])
    }

    private func liveChanged() {
        let selected = selectionSession.map { !$0.isEmpty } ?? false
        if hasSelection != selected { hasSelection = selected }
        if let box = selectionSession?.marquee {
            status?.liveSize = PixelSize(width: Int(box.width), height: Int(box.height))
        } else if let box = shapeSession?.shape.bounds {
            status?.liveSize = PixelSize(width: Int(box.width), height: Int(box.height))
        } else {
            status?.liveSize = nil
        }
        onOverlayChange?()
    }

    // MARK: Canvas size

    /// The largest width or height the canvas can be given.
    static let maximumSide = 20_000

    /// The handle on the canvas's right edge, bottom edge or corner within
    /// `tolerance` pixels of `point`. They sit just outside the picture, as in Paint,
    /// so a press inside the picture never grabs one.
    func canvasHandle(at point: PixelPoint, tolerance: Double) -> CanvasHandle? {
        let bitmap = document.bitmap
        guard !bitmap.contains(point), shapeSession == nil || !(shapeSession!.isDragging) else { return nil }
        let reach = max(tolerance, 1) + 1
        func near(_ value: Int, _ target: Double) -> Bool { abs(Double(value) + 0.5 - target) <= reach }
        let right = near(point.x, Double(bitmap.width) + reach / 2)
        let bottom = near(point.y, Double(bitmap.height) + reach / 2)
        if right && bottom { return .corner }
        if right && near(point.y, Double(bitmap.height) / 2) { return .right }
        if bottom && near(point.x, Double(bitmap.width) / 2) { return .bottom }
        return nil
    }

    /// Crops or extends the canvas from the top-left; new space is Colour 2.
    func setCanvasSize(_ size: PixelSize) {
        commitLive()
        let bitmap = document.bitmap
        guard size.width != bitmap.width || size.height != bitmap.height else { return }
        replacePicture(with: bitmap.withCanvasSize(width: size.width, height: size.height, fill: paint.settings.background),
                       actionName: "Canvas Size")
    }

    // MARK: Clone

    /// Forgets where Clone copies from, so the next click picks a new spot.
    func clearCloneSource() {
        cloneSource = nil
    }

    /// The spot Clone is copying from with the pointer at `pointer`: it moves along
    /// with the brush once there's been a stroke. Nil when there's nothing to show.
    func cloneSpot(for pointer: PixelPoint?) -> PixelPoint? {
        guard let paint, paint.tool == .clone, let source = cloneSource else { return nil }
        guard let offset = source.offset else { return source.point }
        return pointer.map { PixelPoint(x: $0.x + offset.x, y: $0.y + offset.y) }
    }

    /// Undoing the first stroke usually means it went in the wrong place, so the next
    /// one starts from the picked spot again.
    private func cloneUndone(isUndo: Bool) {
        if isUndo, undoManager?.undoActionName == Tool.clone.name, var source = cloneSource, source.strokes > 0 {
            source.strokes -= 1
            if source.strokes == 0 { source.offset = nil }
            cloneSource = source
        }
        // Undoing can also make the picture smaller, once it's happened.
        DispatchQueue.main.async { [weak self] in
            guard let self, let source = cloneSource, !document.bitmap.contains(source.point) else { return }
            clearCloneSource()
        }
    }

    // MARK: Pointer preview

    /// The outline of what the current tool would paint at `point`, drawn under a
    /// hovering pointer or Apple Pencil: a circle for brushes, a square for the
    /// pencil and eraser. Nil for tools without a size.
    func previewOutline(at point: PixelPoint) -> CGPath? {
        let settings = paint.settings, c = point.centre
        let side: Double
        switch paint.tool {
        case .brush:
            let width = settings.brushKind.width(for: settings.lineWidth)
            guard width >= 3 else { return nil }
            return CGPath(ellipseIn: CGRect(x: c.x - width / 2, y: c.y - width / 2, width: width, height: width), transform: nil)
        case .eraseObject:
            let width = Double(settings.markSize)
            return CGPath(ellipseIn: CGRect(x: c.x - width / 2, y: c.y - width / 2, width: width, height: width), transform: nil)
        case .clone:
            // The first click only picks a spot, so there's nothing to show the size of.
            guard cloneSource != nil else { return nil }
            let width = Double(settings.cloneSize)
            return CGPath(ellipseIn: CGRect(x: c.x - width / 2, y: c.y - width / 2, width: width, height: width), transform: nil)
        case .eraser: side = Double(settings.eraserSize)
        case .pencil where settings.pencilSize > 1: side = Double(settings.pencilSize)
        default: return nil
        }
        let origin = CGPoint(x: Double(point.x - Int(side) / 2), y: Double(point.y - Int(side) / 2))
        return CGPath(rect: CGRect(origin: origin, size: CGSize(width: side, height: side)), transform: nil)
    }

    // MARK: Text

    /// The text box as it now stands: as wide as it was dragged, and tall enough
    /// for its text (or as tall as it was dragged, if that's taller).
    var textBoxRect: PixelRect? {
        guard let box = textBox else { return nil }
        let height = max(box.minHeight, paint.settings.textStyle.height(of: box.text, width: box.width))
        return PixelRect(origin: box.origin, width: box.width, height: height)
    }

    /// The text view reports each change of text here.
    func updateText(_ text: String) {
        guard textBox != nil, textBox?.text != text else { return }
        textBox?.text = text
    }

    /// Stamps the typed text onto the picture as one undo step, and ends typing.
    func commitText() {
        guard let rect = textBoxRect, let box = textBox else { return }
        let settings = paint.settings
        textBox = nil
        guard !box.text.isEmpty || settings.textOpaque else { return }
        let before = document.bitmap
        document.edit { bitmap in
            bitmap.drawText(box.text, in: rect, style: settings.textStyle, color: settings.foreground,
                            background: settings.textOpaque ? settings.background : nil, smooth: settings.smoothEdges)
        }
        document.registerUndo(restoring: before, actionName: "Text", undoManager: undoManager)
    }

    // MARK: Clipboard

    func copy() {
        guard let pixels = selectionSession?.selectedPixels(smooth: paint.settings.smoothEdges) else { return }
        Clipboard.write(pixels)
    }

    func cut() {
        copy()
        deleteLive()
    }

    /// Pastes the clipboard's image, if it has one.
    func pasteFromClipboard() {
        #if os(macOS)
        // Refused before decoding: a huge image could run out of memory first.
        if let size = Clipboard.imagePixelSize, max(size.width, size.height) > Self.maximumSide {
            NSSound.beep()
            return
        }
        #endif
        guard let image = Clipboard.readImage() else { return }
        paste(image)
    }

    /// The picture in an image file's data, or nil if it isn't one or is bigger
    /// than the canvas can be. The size is read from the file's header first, so a
    /// huge picture is refused before decoding it could run out of memory.
    static func decodeImage(_ data: Data) -> Bitmap? {
        guard let size = Bitmap.pixelSize(ofImageData: data),
              max(size.width, size.height) <= maximumSide else { return nil }
        return Bitmap(imageData: data)
    }

    /// Pastes the picture in an image file's data (a drop), decoding it in the
    /// background. Beeps if it isn't a picture Seurat can paste.
    func paste(imageData data: Data, actionName: String) {
        paste(actionName: actionName) { Self.decodeImage(data) }
    }

    /// Pastes the picture in an image file (Paste From), reading and decoding it in
    /// the background, so a big file doesn't freeze the window.
    func paste(imageAt url: URL, actionName: String) {
        paste(actionName: actionName) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return (try? Data(contentsOf: url)).flatMap(Self.decodeImage)
        }
    }

    private func paste(actionName: String, decode: @escaping @Sendable () -> Bitmap?) {
        Task { @MainActor [weak self] in
            let image = await Task.detached(priority: .userInitiated, operation: decode).value
            guard let self else { return }
            guard let image else {
                #if os(macOS)
                NSSound.beep()
                #endif
                return
            }
            paste(image, actionName: actionName)
        }
    }

    /// Floats `image` at the top-left of the visible picture, growing the picture if
    /// it doesn't fit, ready to be moved into place.
    func paste(_ image: Bitmap, at position: PixelPoint? = nil, actionName: String = "Paste") {
        // The picture grows to fit what's pasted, so it mustn't pass the size limit.
        guard image.width <= Self.maximumSide, image.height <= Self.maximumSide else {
            #if os(macOS)
            NSSound.beep()
            #endif
            return
        }
        commitLive()
        paint.select(.select)
        // Pulled back towards the top-left if pasting at the visible origin would
        // push the picture past the limit.
        let visible = position ?? visibleOrigin()
        let origin = PixelPoint(x: min(visible.x, Self.maximumSide - image.width),
                                y: min(visible.y, Self.maximumSide - image.height))
        let session = SelectionSession.pasting(image, at: origin, onto: document.bitmap, fillColor: paint.settings.background)
        selectionSession = session
        liveUndoRegistered = false
        renderLive()
        liveUndoRecord = document.registerUndo(restoring: session.original, actionName: actionName,
                                               undoManager: undoManager, compactNow: false)
        liveUndoRegistered = true
    }

    func selectAll() {
        commitLive()
        paint.select(.select)
        selectionSession = .all(of: document.bitmap, fillColor: paint.settings.background)
        liveUndoRegistered = false
    }

    // MARK: Subject

    /// The selected pixels, if anything is selected: Image Playground's starting point.
    var selectionImage: Bitmap? {
        hasSelection ? selectionSession?.selectedPixels(smooth: paint.settings.smoothEdges) : nil
    }

    /// What to do with the subject the subject finder picks out.
    enum SubjectAction {
        /// Float a copy of the subject over the picture, ready to move.
        case lift
        /// Replace everything but the subject with Colour 2.
        case removeBackground
        /// Copy the subject, with a see-through background, for other apps.
        case copy
    }

    /// Finds the subject of the selection, or of the whole picture if nothing is
    /// selected, and lifts, keeps or copies it.
    func useSubject(_ action: SubjectAction) {
        guard !isFindingSubject else { return }
        let source: Bitmap, origin: PixelPoint
        if hasSelection, let session = selectionSession,
           let content = session.selectedContent(smooth: paint.settings.smoothEdges) {
            source = content
            origin = PixelPoint(x: session.frame.minX, y: session.frame.minY)
        } else {
            source = document.bitmap
            origin = PixelPoint(x: 0, y: 0)
        }
        isFindingSubject = true
        // The finder works in the background while editing carries on. Its answer is
        // for the picture as it was, so it's only used if nothing has changed since.
        let changeCount = document.changeCount
        Task { @MainActor in
            defer { isFindingSubject = false }
            let mask: [UInt8]?
            do {
                mask = try await SubjectFinder.mask(for: source)
            } catch {
                subjectProblem = "The subject finder isn't available here: \(error.localizedDescription)"
                return
            }
            guard let mask, let box = SubjectCutout.subjectBounds(of: mask, width: source.width, height: source.height) else {
                subjectProblem = "Seurat couldn't find a clear subject. Try selecting the area around it first."
                return
            }
            if action != .copy, document.changeCount != changeCount {
                subjectProblem = "The picture changed while Seurat was looking for the subject, so it was left as it is. Please try again."
                return
            }
            switch action {
            case .lift:
                let subject = SubjectCutout.subject(of: source, mask: mask).cropped(to: box)
                paste(subject, at: PixelPoint(x: origin.x + box.minX, y: origin.y + box.minY), actionName: "Lift Subject")
            case .copy:
                Clipboard.write(SubjectCutout.subject(of: source, mask: mask).cropped(to: box))
            case .removeBackground:
                commitLive()
                var picture = document.bitmap
                picture.stamp(SubjectCutout.removingBackground(of: source, mask: mask, fill: paint.settings.background),
                              at: origin)
                replacePicture(with: picture, actionName: "Remove Background")
            }
        }
    }

    // MARK: Erase Object

    /// A click marks the object there (or a brush-sized spot, where the system has no
    /// object finder). A right-click takes away the mark it lands on.
    private func clickedToMark(at point: PixelPoint, button: PointerButton, before: ObjectMarks) {
        guard document.bitmap.contains(point) else { return }
        var marked = before
        if button == .secondary {
            marked.removeMark(at: point)
            marks = marked
            return
        }
        guard ObjectPicker.isAvailable else {
            marked.paint(from: point, to: point, size: paint.settings.markSize)
            marks = marked
            return
        }
        let picture = document.bitmap, round = marksRound
        picksWaiting += 1
        isPickingObject = true
        Task { @MainActor in
            defer {
                picksWaiting -= 1
                isPickingObject = picksWaiting > 0
            }
            do {
                let found = try await ObjectPicker.object(at: point, in: picture)
                // Its answer is for the picture and marks as they were at the click.
                guard round == marksRound, paint.tool == .eraseObject else { return }
                guard let found else {
                    eraseProblem = "Seurat couldn't find an object there. Try brushing over it instead."
                    return
                }
                var marked = marks ?? ObjectMarks(width: picture.width, height: picture.height)
                marked.add(found: found)
                marks = marked
            } catch {
                guard round == marksRound, paint.tool == .eraseObject else { return }
                eraseProblem = "The object finder isn't available right now. You can brush over what you want to erase instead."
            }
        }
    }

    func clearMarks() {
        marksRound += 1
        marking = nil
        if marks != nil { marks = nil }
    }

    /// Erases what's marked, filling in what might have been behind it, as one undo
    /// step.
    func eraseMarked() {
        guard let marks, hasMarks, !isErasing, !isPickingObject else { return }
        let picture = document.bitmap, changeCount = document.changeCount
        isErasing = true
        Task { @MainActor in
            defer { isErasing = false }
            do {
                let erased = try await ObjectEraser.erase(marks, from: picture) { _ in }
                guard document.changeCount == changeCount else {
                    eraseProblem = "The picture changed while Seurat was erasing, so it was left as it is. Please try again."
                    return
                }
                replacePicture(with: erased, actionName: "Erase Object")
            } catch is ObjectFill.NothingLeft {
                eraseProblem = "Too much is marked. Leave some of the picture around the object, so Seurat can see what to fill in with."
            } catch {
                eraseProblem = error.localizedDescription
            }
        }
    }

    /// Reads the words in the selection, or the whole picture if nothing is
    /// selected, and shows them ready to copy.
    func findText() {
        guard !isFindingText else { return }
        let source = selectionImage ?? document.bitmap
        isFindingText = true
        Task { @MainActor in
            defer { isFindingText = false }
            // A failure (text recognition missing) reads as no text found.
            foundText = (try? await TextFinder.text(in: source)) ?? ""
        }
    }

    /// Enlarges the picture (or without `includingCanvas`, just the selection)
    /// `factor` times with the on-device AI model, like Resize does but sharpening
    /// rather than blurring.
    /// `beforeApplying` runs once the result is ready: Resize and Skew closes
    /// itself there, as the canvas misses size changes made under a sheet.
    func enlargeWithAI(factor: Int, includingCanvas: Bool, progress: @escaping @MainActor (Double) -> Void,
                       beforeApplying: () -> Void) async throws {
        let source: Bitmap
        if !includingCanvas, hasSelection,
           let content = selectionSession?.selectedContent(smooth: paint.settings.smoothEdges) {
            source = content
        } else {
            source = document.bitmap
        }
        let result = try await AIEnlarger.enlarge(source, factor: factor, background: paint.settings.background,
                                                  progress: progress)
        beforeApplying()
        resize("AI Enlarge", includingCanvas: includingCanvas) { _ in result }
    }

    /// The biggest side AI Enlarge will make, to keep it quick and within memory.
    static let maximumAIEnlargedSide = 8192

    #if os(macOS)
    /// The picture's own pixel at a point on screen, if the picture is showing
    /// there; set by the canvas.
    var pixelOnScreen: ((CGPoint) -> Color32?)?

    /// The colour picker: picks the tool and opens macOS's magnifier, which picks
    /// from anywhere on screen. A click on the picture takes its exact pixel; a
    /// colour from elsewhere (another app, the desktop) is also kept in the custom
    /// colours. It goes into the selected colour slot.
    func pickColourWithMagnifier() {
        paint.select(.pickColor)
        NSColorSampler().show { [weak self] picked in
            guard let self, let picked else { return }
            if let exact = pixelOnScreen?(NSEvent.mouseLocation) {
                paint.choose(exact)
                PickedColourTag.show(exact, slot: paint.activeSlot == .one ? "Colour 1" : "Colour 2", at: NSEvent.mouseLocation)
                return
            }
            guard let rgb = picked.usingColorSpace(.sRGB) else { return }
            func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
            let colour = Color32(red: byte(rgb.redComponent), green: byte(rgb.greenComponent), blue: byte(rgb.blueComponent))
            paint.choose(colour)
            paint.addCustomColor(colour)
            PickedColourTag.show(colour, slot: paint.activeSlot == .one ? "Colour 1" : "Colour 2", at: NSEvent.mouseLocation)
        }
    }
    #endif

    // MARK: Image commands

    /// Crops the picture to the selection.
    /// The two ways of finding a selection's colour.
    enum SelectionColour {
        /// The light-correct average, as if the area were blurred.
        case average
        /// The middle value of each of red, green and blue, which specks don't sway.
        case median
        /// The colour covering the most of the area.
        case mostCommon
    }

    /// Sets Colour 1 (or Colour 2 for the secondary button) to the selection's
    /// average, median or most common colour, as the colour picker does.
    func useSelectionColour(_ kind: SelectionColour, for button: PointerButton) {
        guard let pixels = selectionSession?.selectedContent(smooth: paint.settings.smoothEdges) else { return }
        let colour: Color32?
        switch kind {
        case .average: colour = AverageColour.average(of: pixels)
        case .median: colour = AverageColour.median(of: pixels)
        case .mostCommon: colour = AverageColour.mostCommon(in: pixels)?.color
        }
        if let colour { paint.applyPicked(colour, for: button) }
    }

    func crop() {
        guard let pixels = selectionSession?.selectedPixels(smooth: paint.settings.smoothEdges) else { return }
        commitLive()
        replacePicture(with: pixels, actionName: "Crop")
    }

    /// Applies `transform` to the selection if there is one, otherwise to the whole
    /// picture (where any see-through corners, from skewing, become Colour 2).
    func transform(_ actionName: String, _ transform: @escaping (Bitmap) -> Bitmap) {
        let smooth = paint.settings.smoothEdges
        if var session = selectionSession, !session.isEmpty {
            session.transformContent(smooth: smooth, transform)
            selectionSession = session
            renderLive()
            registerLiveUndo()
            return
        }
        commitLive()
        let background = paint.settings.background
        replacePicture(with: transform(document.bitmap).flattened(onto: background), actionName: actionName)
    }

    /// Resizes or skews the whole picture, canvas and all, whatever's selected; or
    /// without `includingCanvas`, just the image: the selection, or everything on the
    /// canvas if nothing is selected, leaving the canvas the size it was.
    func resize(_ actionName: String, includingCanvas: Bool, _ change: @escaping (Bitmap) -> Bitmap) {
        if includingCanvas {
            commitLive()
        } else if !hasSelection {
            selectAll()
        }
        transform(actionName, change)
    }

    /// The size Resize and Skew starts from.
    func resizeTargetSize(includingCanvas: Bool) -> PixelSize {
        includingCanvas ? PixelSize(width: document.bitmap.width, height: document.bitmap.height) : transformTargetSize
    }

    /// Hides what's selected, such as a name or a face in a screenshot.
    func hideSelection(_ hiding: Bitmap.Hiding) {
        guard hasSelection else { return }
        transform("Hide") { $0.hidden(by: hiding) }
    }

    /// Puts `picture` in a new, empty document as an edit, so the document counts as
    /// changed and closing it offers to save.
    func startWith(_ picture: Bitmap) {
        replacePicture(with: picture, actionName: "New from Clipboard")
    }

    /// The size a transform starts from: the selection's, or the picture's.
    var transformTargetSize: PixelSize {
        if hasSelection, let box = selectionSession?.marquee {
            return PixelSize(width: Int(box.width), height: Int(box.height))
        }
        return PixelSize(width: document.bitmap.width, height: document.bitmap.height)
    }

    private func replacePicture(with picture: Bitmap, actionName: String) {
        // The marks and Clone's source are for the picture as it was.
        clearMarks()
        clearCloneSource()
        let before = document.bitmap
        document.edit { $0 = picture }
        document.registerUndo(restoring: before, actionName: actionName, undoManager: undoManager)
    }

    // MARK: Observing

    private func observePaint() {
        paintObservers = [
            // Picking another tool commits the live shape or selection.
            paint.$tool.sink { [weak self] tool in
                guard let self else { return }
                if tool != .text { commitText() }
                if let session = shapeSession, tool != session.tool { commitLive() }
                if tool != .eraseObject { clearMarks() }
                // Going to Erase Object with something selected marks it. Not if it's
                // been moved or pasted: then it's something being put in, not taken out.
                if tool == .eraseObject, let session = selectionSession, !session.isEmpty, !session.isModified,
                   let area = session.selectedPixels(smooth: false) {
                    commitLive()
                    var marked = ObjectMarks(width: document.bitmap.width, height: document.bitmap.height)
                    marked.add(area, at: PixelPoint(x: session.frame.minX, y: session.frame.minY))
                    marks = marked
                }
                if let session = selectionSession, tool != (session.mode == .rectangle ? .select : .freeFormSelect) { commitLive() }
            },
            // Colour, size, outline/fill, smoothing and transparency restyle it.
            // @Published sends the new value before storing it, so pass it on.
            paint.$settings.sink { [weak self] settings in
                self?.renderLive(with: settings)
                // The text view restyles itself once the new settings are stored.
                if self?.textBox != nil { DispatchQueue.main.async { self?.onTextBoxChange?() } }
            },
        ]
    }

    private func observeUndo() {
        let center = NotificationCenter.default
        // Undo or redo replaces the picture, so whatever was live simply stops being live.
        undoObservers = [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange].map { name in
            center.publisher(for: name, object: undoManager).sink { [weak self] _ in
                guard let self else { return }
                clearMarks()
                cloneUndone(isUndo: name == .NSUndoManagerWillUndoChange)
                guard hasLiveItem else { return }
                // A live item already drawn on the picture but without an undo step yet
                // (a curve still being bent, a polygon still gaining corners) comes off
                // first, so the undo starts from the picture without it rather than
                // leaving it baked in.
                if !liveUndoRegistered {
                    if let session = shapeSession {
                        document.edit { $0 = session.original }
                    } else if let session = selectionSession, session.isModified {
                        document.edit { $0 = session.original }
                    }
                }
                shapeSession = nil
                selectionSession = nil
                liveUndoRecord = nil
            }
        }
    }
}

/// The Text tool's box: where it is, how wide, and what's been typed.
struct TextBox: Equatable {
    var origin: PixelPoint
    var width: Int
    var minHeight: Int
    var text = ""
}

/// The handles for dragging the canvas bigger or smaller.
enum CanvasHandle {
    case right, bottom, corner

    var movesRight: Bool { self != .bottom }
    var movesBottom: Bool { self != .right }
}

struct PixelSize: Equatable {
    var width: Int
    var height: Int
}

extension PixelPoint {
    /// The pixel containing a point in canvas coordinates, where 1 point = 1 pixel.
    init(_ point: CGPoint) {
        self.init(x: Int(point.x.rounded(.down)), y: Int(point.y.rounded(.down)))
    }
}
