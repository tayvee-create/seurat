#if os(macOS)
import AppKit
import Combine
import SeuratEngine
import SwiftUI

/// The scrollable, zoomable drawing area on the Mac. Zoom is NSScrollView
/// magnification, so the canvas view itself always works in image pixels and the
/// layer's nearest-neighbour filter keeps every pixel a crisp square.
struct CanvasScrollView: NSViewRepresentable {
    let document: SeuratDocument
    let paint: PaintState
    let status: StatusModel
    @Binding var zoom: CGFloat
    let undoManager: UndoManager?

    func makeCoordinator() -> Coordinator {
        Coordinator(zoom: $zoom)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.contentView = TopLeftClipView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = Zoom.levels.first!
        scrollView.maxMagnification = Zoom.levels.last!
        scrollView.backgroundColor = CanvasStyle.workspace
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: CanvasStyle.margin, left: CanvasStyle.margin,
                                                bottom: CanvasStyle.margin, right: CanvasStyle.margin)
        scrollView.documentView = MacCanvasView(stroke: StrokeController(document: document, paint: paint))

        context.coordinator.observe(scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        let canvas = scrollView.documentView as! MacCanvasView
        canvas.show(document)
        canvas.matchBitmapSize()
        canvas.stroke.paint = paint
        canvas.stroke.undoManager = undoManager
        canvas.status = status
        // Zoomed out, smoothing averages pixels so thin lines don't break up.
        canvas.layer?.minificationFilter = paint.settings.smoothEdges ? .linear : .nearest
        if abs(scrollView.magnification - zoom) > 0.001 {
            scrollView.magnification = zoom
        }
        canvas.updateOverlay()
    }

    final class Coordinator {
        var zoom: Binding<CGFloat>
        private var observer: NSObjectProtocol?

        init(zoom: Binding<CGFloat>) {
            self.zoom = zoom
        }

        /// Keeps the zoom readouts in step with trackpad pinches.
        func observe(_ scrollView: NSScrollView) {
            observer = NotificationCenter.default.addObserver(
                forName: NSScrollView.didEndLiveMagnifyNotification, object: scrollView, queue: .main
            ) { [weak self] _ in
                self?.zoom.wrappedValue = scrollView.magnification
                (scrollView.documentView as? MacCanvasView)?.updateOverlay()
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}

/// Pins a canvas smaller than the window to the top-left,
/// rather than AppKit's default bottom-left.
private final class TopLeftClipView: NSClipView {
    override var isFlipped: Bool { true }
}

final class MacCanvasView: NSView {
    let stroke: StrokeController
    weak var status: StatusModel?
    private var overlay: SelectionOverlay!

    init(stroke: StrokeController) {
        self.stroke = stroke
        super.init(frame: .zero)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        overlay = SelectionOverlay(in: layer!)
        stroke.onOverlayChange = { [weak self] in self?.updateOverlay() }
    }

    private var zoom: CGFloat {
        enclosingScrollView?.magnification ?? 1
    }

    /// Redraws the live shape's selection box and handles.
    func updateOverlay() {
        let session = stroke.shapeSession
        overlay.update(box: session?.selectionBox, handles: session?.handles ?? [], zoom: zoom,
                       screenScale: window?.backingScaleFactor ?? 2)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    private var documentObserver: AnyCancellable?

    /// Redraws whenever the document changes — strokes, undo, redo or revert — rather
    /// than waiting for SwiftUI, which doesn't update a representable whose inputs
    /// haven't changed.
    func show(_ document: SeuratDocument) {
        guard documentObserver == nil || stroke.document !== document else { return }
        stroke.document = document
        documentObserver = document.objectWillChange.sink { [weak self] in self?.needsDisplay = true }
        needsDisplay = true
    }

    /// AppKit calls this once per frame at most, after the change has landed.
    override func updateLayer() {
        matchBitmapSize()
        layer?.contents = stroke.document.bitmap.makeCGImage()
    }

    func matchBitmapSize() {
        let bitmap = stroke.document.bitmap
        let size = CGSize(width: bitmap.width, height: bitmap.height)
        if frame.size != size { setFrameSize(size) }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        reportCursor(pixel(for: event))
    }

    override func mouseExited(with event: NSEvent) {
        status?.cursor = nil
        status?.colorUnderPointer = nil
    }

    /// Shows the pixel under the pointer in the status bar, or clears it off the
    /// image. With the colour picker, also shows the colour there.
    private func reportCursor(_ point: PixelPoint) {
        let bitmap = stroke.document.bitmap
        status?.cursor = bitmap.contains(point) ? point : nil
        status?.colorUnderPointer = stroke.paint.tool == .pickColor ? bitmap[point] : nil
    }

    // Right-drag and Control-drag draw with Colour 2.

    override func mouseDown(with event: NSEvent) {
        let button: PointerButton = event.modifierFlags.contains(.control) ? .secondary : .primary
        press(event, button: button)
    }

    override func rightMouseDown(with event: NSEvent) {
        press(event, button: .secondary)
    }

    private func press(_ event: NSEvent, button: PointerButton) {
        window?.makeFirstResponder(self)
        // Handles are easy to grab: 5 screen points either way at any zoom.
        stroke.begin(at: pixel(for: event), button: button, clickCount: event.clickCount, tolerance: 5 / zoom)
    }

    // Return and Escape stamp a live shape onto the picture; Delete removes it.

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard stroke.shapeSession != nil else { return super.keyDown(with: event) }
        switch event.keyCode {
        case 36, 76, 53: stroke.commitShape()      // Return, Enter, Escape
        case 51, 117: stroke.deleteShape()        // Delete, Forward Delete
        default: super.keyDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = pixel(for: event)
        stroke.move(to: point, constrained: event.modifierFlags.contains(.shift))
        reportCursor(point)
    }

    override func rightMouseDragged(with event: NSEvent) {
        mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        stroke.end()
    }

    override func rightMouseUp(with event: NSEvent) {
        stroke.end()
    }

    private func pixel(for event: NSEvent) -> PixelPoint {
        PixelPoint(convert(event.locationInWindow, from: nil))
    }
}

enum CanvasStyle {
    /// The gap between the picture and the edge of the workspace.
    static let margin: CGFloat = 6

    /// The soft blue-grey workspace behind the picture, darker in dark mode.
    static let workspace = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x1E / 255, green: 0x1F / 255, blue: 0x22 / 255, alpha: 1)
            : NSColor(srgbRed: 0xC9 / 255, green: 0xD3 / 255, blue: 0xE2 / 255, alpha: 1)
    }
}
#endif
