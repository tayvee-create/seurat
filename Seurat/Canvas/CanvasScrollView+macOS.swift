#if os(macOS)
import AppKit
import Combine
import SeuratEngine
import SwiftUI

/// The scrollable, zoomable drawing area on the Mac. Zoom is NSScrollView
/// magnification, so the canvas view itself always works in image pixels and the
/// layer's nearest-neighbour filter keeps every pixel a crisp square.
struct CanvasScrollView: NSViewRepresentable {
    let editor: CanvasEditor
    let paint: PaintState
    let status: StatusModel
    @Binding var zoom: CGFloat
    let undoManager: UndoManager?
    let showsGrid: Bool
    let showsRulers: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(zoom: $zoom)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = ZoomingScrollView()
        scrollView.contentView = TopLeftClipView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = Zoom.levels.first!
        scrollView.maxMagnification = Zoom.levels.last!
        scrollView.backgroundColor = CanvasStyle.workspace
        scrollView.automaticallyAdjustsContentInsets = false
        let margin = CanvasStyle.margin, edge = showsRulers ? 0 : margin
        scrollView.contentInsets = NSEdgeInsets(top: edge, left: edge, bottom: margin, right: margin)
        scrollView.documentView = MacCanvasView(editor: editor)
        // Rulers measure in picture pixels.
        NSRulerView.registerUnit(withName: Self.pixelUnit, abbreviation: "px", unitToPointsConversionFactor: 1,
                                 stepUpCycle: [10], stepDownCycle: [0.5, 0.2])
        scrollView.hasHorizontalRuler = true
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = showsRulers
        for ruler in [scrollView.horizontalRulerView, scrollView.verticalRulerView] {
            ruler?.measurementUnits = Self.pixelUnit
            ruler?.reservedThicknessForMarkers = 0
            ruler?.reservedThicknessForAccessoryView = 0
            // Since macOS 14 views don't clip their drawing by default, and the
            // rulers draw ticks past their ends, up over the ribbon.
            ruler?.clipsToBounds = true
        }
        scrollView.clipsToBounds = true

        context.coordinator.observe(scrollView)
        // Command-Control with the scroll wheel zooms about the pointer.
        scrollView.onWheelZoom = { [weak scrollView] in
            guard let scrollView else { return }
            context.coordinator.zoom.wrappedValue = scrollView.magnification
            (scrollView.documentView as? MacCanvasView)?.updateOverlay()
        }
        // The Magnifier: one zoom step in or out, keeping the clicked point in view.
        let coordinator = context.coordinator
        editor.onZoom = { [weak scrollView] zoomIn, point in
            guard let scrollView, let canvas = scrollView.documentView else { return }
            let current = scrollView.magnification
            let target = zoomIn ? Zoom.next(above: current) : Zoom.previous(below: current)
            scrollView.setMagnification(target, centeredAt: scrollView.contentView.convert(point.centre, from: canvas))
            coordinator.zoom.wrappedValue = target
            (canvas as? MacCanvasView)?.updateOverlay()
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        let canvas = scrollView.documentView as! MacCanvasView
        canvas.matchBitmapSize()
        editor.paint = paint
        canvas.watchTool()
        editor.undoManager = undoManager
        editor.status = status
        canvas.status = status
        canvas.showsGrid = showsGrid
        if scrollView.rulersVisible != showsRulers {
            scrollView.rulersVisible = showsRulers
            // AppKit puts the rulers inside the content insets, which would leave a
            // strip of picture showing above and beside them. With rulers, the
            // picture starts right against them instead.
            let margin = CanvasStyle.margin, edge = showsRulers ? 0 : margin
            scrollView.contentInsets = NSEdgeInsets(top: edge, left: edge, bottom: margin, right: margin)
        }
        canvas.window?.invalidateCursorRects(for: canvas)
        // Zoomed out, smoothing averages pixels so thin lines don't break up.
        canvas.tiles.minificationFilter = paint.settings.smoothEdges ? .linear : .nearest
        if abs(scrollView.magnification - zoom) > 0.001 {
            scrollView.magnification = zoom
        }
        canvas.updateOverlay()
    }

    private static let pixelUnit = NSRulerView.UnitName("Pixels")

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

/// The canvas's scroll view: holding Command and Control while scrolling zooms
/// instead, centred on the pointer. Each click of a mouse wheel is one zoom step
/// (as the Magnifier takes); a trackpad's smooth scrolling zooms smoothly.
final class ZoomingScrollView: NSScrollView {
    /// Called after a wheel zoom so the zoom readout and overlay can follow.
    var onWheelZoom: (() -> Void)?
    /// The keys that turn scrolling into zooming.
    private static let zoomKeys: NSEvent.ModifierFlags = [.command, .control]

    override func scrollWheel(with event: NSEvent) {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).isSuperset(of: Self.zoomKeys) else {
            super.scrollWheel(with: event)
            return
        }
        // Positive means the wheel rolled away from you (or fingers moved up),
        // whichever way the Mac's scroll direction is set: that zooms in.
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta }
        guard delta != 0 else { return }
        let pointer = contentView.convert(event.locationInWindow, from: nil)
        let current = magnification
        let target: CGFloat
        if event.hasPreciseScrollingDeltas {
            target = min(max(current * exp(delta * 0.01), minMagnification), maxMagnification)
        } else {
            target = delta > 0 ? Zoom.next(above: current) : Zoom.previous(below: current)
        }
        guard abs(target - current) > 0.0001 else { return }
        setMagnification(target, centeredAt: pointer)
        onWheelZoom?()
    }
}

/// Pins a canvas smaller than the window to the top-left,
/// rather than AppKit's default bottom-left.
private final class TopLeftClipView: NSClipView {
    override var isFlipped: Bool { true }

    /// The canvas size handles sit just outside the picture, so send presses there
    /// to the canvas too.
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let canvas = documentView as? MacCanvasView, canvas.hasCanvasHandle(at: canvas.convert(point, from: superview)) {
            return canvas
        }
        return super.hitTest(point)
    }
}

final class MacCanvasView: NSView {
    let editor: CanvasEditor
    weak var status: StatusModel?
    private var overlay: SelectionOverlay!
    private(set) var tiles: CanvasTiles!
    private var documentObserver: AnyCancellable?
    private var textView: NSTextView?
    /// Typing in the text box undoes here, not in the document: the box's edits stop
    /// mattering once its text is stamped, which is one "Text" step of its own.
    private var textUndoManager = UndoManager()
    var showsGrid = false {
        didSet { if showsGrid != oldValue { updateOverlay() } }
    }
    /// Where a Hand drag started: the pointer in the window and the view's origin.
    private var panStart: (pointer: NSPoint, origin: NSPoint)?
    /// Holding Space turns any tool into the Hand for as long as it's held.
    private var spaceHeld = false {
        didSet { if spaceHeld != oldValue { refreshCursor() } }
    }

    private var isHandActive: Bool { editor.paint.tool == .hand || spaceHeld }
    /// With the Colour picker: the magnifier over the picture, and a watch for the
    /// pointer leaving the window, which hands over to the macOS magnifier.
    private let loupe = ColourLoupe()
    private var showsLoupe: Bool { editor.paint?.tool == .pickColor && !isHandActive && !editor.isSamplingScreen }
    private var leaveWatch: Timer?
    /// Whether leaving the window should open the macOS magnifier: set once the
    /// pointer is back inside, so it doesn't reopen straight after a pick.
    private var leaveArmed = false
    private var toolObserver: AnyCancellable?

    init(editor: CanvasEditor) {
        self.editor = editor
        super.init(frame: .zero)
        wantsLayer = true
        tiles = CanvasTiles(in: layer!)
        overlay = SelectionOverlay(in: layer!)
        editor.onOverlayChange = { [weak self] in self?.updateOverlay() }
        editor.onTextBoxChange = { [weak self] in self?.updateTextView() }
        editor.pixelOnScreen = { [weak self] screenPoint in self?.pixel(atScreenPoint: screenPoint) }
        editor.bringWindowForward = { [weak self] in
            NSApp.activate()
            self?.window?.makeKeyAndOrderFront(nil)
        }
        editor.visibleOrigin = { [weak self] in
            guard let self else { return PixelPoint(x: 0, y: 0) }
            let origin = visibleRect.origin
            return PixelPoint(x: max(Int(origin.x.rounded(.up)), 0), y: max(Int(origin.y.rounded(.up)), 0))
        }
        // Redraw whenever the picture changes (strokes, undo, paste, revert) rather
        // than waiting for SwiftUI, which doesn't update a representable whose inputs
        // haven't changed.
        // A new size is shown as soon as the change has landed (this fires just
        // before): a change made by background work, such as AI Enlarge, has no
        // event behind it, and the display pass alone left the old tiles showing.
        documentObserver = editor.document.objectWillChange.sink { [weak self] in
            self?.needsDisplay = true
            DispatchQueue.main.async { self?.showNewSize() }
        }
        matchBitmapSize()
        needsDisplay = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    private var zoom: CGFloat {
        enclosingScrollView?.magnification ?? 1
    }

    /// Redraws the outline and handles of the live shape or selection.
    func updateOverlay() {
        let overlayShape = editor.overlayGeometry
        let screenScale = window?.backingScaleFactor ?? 2
        overlay.update(box: overlayShape.box, handles: overlayShape.handles, path: overlayShape.path, zoom: zoom,
                       screenScale: screenScale)
        overlay.updateCanvasHandles(size: bounds.size, zoom: zoom, screenScale: screenScale)
        overlay.updateGrid(size: showsGrid ? bounds.size : nil, zoom: zoom, screenScale: screenScale)
    }

    /// Whether `point`, in canvas coordinates, is on a canvas size handle.
    func hasCanvasHandle(at point: NSPoint) -> Bool {
        editor.canvasHandle(at: PixelPoint(point), tolerance: 5 / zoom) != nil
    }

    /// AppKit calls this once per frame at most, after the change has landed.
    override func updateLayer() {
        matchBitmapSize()
        tiles.show(editor.document.bitmap, redraw: editor.document.takePendingRedraw())
    }

    private func showNewSize() {
        let bitmap = editor.document.bitmap
        guard frame.size != CGSize(width: bitmap.width, height: bitmap.height) else { return }
        matchBitmapSize()
        tiles.show(bitmap, redraw: editor.document.takePendingRedraw())
    }

    func matchBitmapSize() {
        let bitmap = editor.document.bitmap
        let size = CGSize(width: bitmap.width, height: bitmap.height)
        if frame.size != size {
            setFrameSize(size)
            updateOverlay()
        }
    }

    /// Takes keyboard focus when the window opens, so ⌘V works straight away.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let self, let window, window.firstResponder === window else { return }
            window.makeFirstResponder(self)
        }
    }

    override func resetCursorRects() {
        let cursor: NSCursor = isHandActive ? (panStart == nil ? .openHand : .closedHand)
            : showsLoupe ? Self.hiddenCursor : .crosshair
        addCursorRect(visibleRect, cursor: cursor)
    }

    /// No pointer over the picture with the Colour picker: the loupe stands in for it.
    private static let hiddenCursor = NSCursor(image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)

    // MARK: Colour picker

    /// Follows the tool: the loupe and the leave watch run only with the Colour picker.
    func watchTool() {
        guard toolObserver == nil, let paint = editor.paint else { return }
        toolObserver = paint.$tool.sink { [weak self] tool in
            DispatchQueue.main.async { self?.toolChanged(to: tool) }
        }
    }

    private func toolChanged(to tool: Tool) {
        window?.invalidateCursorRects(for: self)
        if tool == .pickColor {
            guard leaveWatch == nil else { return }
            // Picked from the ribbon or the menu: ready as soon as the pointer leaves.
            leaveArmed = window.map { $0.frame.contains(NSEvent.mouseLocation) } ?? false
            leaveWatch = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.checkPointerLeft() }
        } else {
            loupe.hide()
            leaveWatch?.invalidate()
            leaveWatch = nil
        }
    }

    /// Opens the macOS magnifier when the pointer leaves this window for the rest
    /// of the screen (not the menu bar or the Dock), so colours can be picked from
    /// other apps.
    private func checkPointerLeft() {
        guard let window, window.isVisible, !editor.isSamplingScreen else { return }
        let pointer = NSEvent.mouseLocation
        if window.frame.contains(pointer) {
            // Only when this window is really under the pointer, not hidden behind another app's.
            let topmost = NSWindow.windowNumber(at: pointer, belowWindowWithWindowNumber: 0)
            if topmost == window.windowNumber || window.childWindows?.contains(where: { $0.windowNumber == topmost }) == true {
                leaveArmed = true
            }
            return
        }
        guard leaveArmed, NSApp.isActive, window.isKeyWindow, NSApp.modalWindow == nil, window.attachedSheet == nil,
              NSScreen.screens.contains(where: { $0.visibleFrame.contains(pointer) }) else { return }
        leaveArmed = false
        loupe.hide()
        editor.pickColourWithMagnifier()
    }


    private func refreshCursor() {
        window?.invalidateCursorRects(for: self)
        if isHandActive {
            (panStart == nil ? NSCursor.openHand : NSCursor.closedHand).set()
        }
    }

    // MARK: Hand

    /// Starts dragging the view if the Hand is in use.
    private func beginPan(_ event: NSEvent) -> Bool {
        guard isHandActive, let clip = enclosingScrollView?.contentView else { return false }
        panStart = (event.locationInWindow, clip.bounds.origin)
        refreshCursor()
        return true
    }

    /// Moves the view so the picture follows the pointer.
    private func pan(_ event: NSEvent) -> Bool {
        guard let start = panStart, let scrollView = enclosingScrollView else { return false }
        let clip = scrollView.contentView
        let scale = scrollView.magnification
        let pointer = event.locationInWindow
        // The clip view is flipped, so moving the pointer up shows more of the bottom.
        var origin = NSPoint(x: start.origin.x - (pointer.x - start.pointer.x) / scale,
                             y: start.origin.y + (pointer.y - start.pointer.y) / scale)
        origin = clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin
        clip.scroll(to: origin)
        scrollView.reflectScrolledClipView(clip)
        return true
    }

    private func endPan() -> Bool {
        guard panStart != nil else { return false }
        panStart = nil
        refreshCursor()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        reportCursor(pixel(for: event))
    }

    override func mouseExited(with event: NSEvent) {
        loupe.hide()
        status?.cursor = nil
        status?.colorUnderPointer = nil
        overlay.updateCursor(nil, zoom: zoom, screenScale: window?.backingScaleFactor ?? 2)
    }

    /// Shows the pixel under the pointer in the status bar, or clears it off the
    /// image. With the colour picker, also shows the colour there.
    private func reportCursor(_ point: PixelPoint) {
        let bitmap = editor.document.bitmap
        status?.cursor = bitmap.contains(point) ? point : nil
        status?.colorUnderPointer = editor.paint.tool == .pickColor ? bitmap[point] : nil
        overlay.updateCursor(editor.previewOutline(at: point), zoom: zoom, screenScale: window?.backingScaleFactor ?? 2)
        watchTool()
        if showsLoupe {
            loupe.show(around: point, of: bitmap, at: NSEvent.mouseLocation, above: window)
        } else {
            loupe.hide()
        }
    }

    /// Pen pressure from a graphics tablet; mice and trackpads always press fully.
    private func pressure(for event: NSEvent) -> Double {
        event.subtype == .tabletPoint ? Double(event.pressure) * 2 : 1
    }

    // MARK: Mouse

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
        if beginPan(event) { return }
        // Handles are easy to grab: 5 screen points either way at any zoom.
        editor.begin(at: pixel(for: event), button: button, clickCount: event.clickCount, tolerance: 5 / zoom,
                     pressure: pressure(for: event))
    }

    override func mouseDragged(with event: NSEvent) {
        if pan(event) { return }
        let point = pixel(for: event)
        editor.move(to: point, constrained: event.modifierFlags.contains(.shift), pressure: pressure(for: event))
        reportCursor(point)
    }

    override func rightMouseDragged(with event: NSEvent) {
        mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        if endPan() { return }
        editor.end()
    }

    override func rightMouseUp(with event: NSEvent) {
        if endPan() { return }
        editor.end()
    }

    /// The picture's pixel at a point on screen, if this canvas is showing it there
    /// and no other window covers it.
    private func pixel(atScreenPoint screenPoint: CGPoint) -> Color32? {
        guard let window, NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0) == window.windowNumber else { return nil }
        let local = convert(window.convertPoint(fromScreen: screenPoint), from: nil)
        guard visibleRect.contains(local) else { return nil }
        let point = PixelPoint(local), bitmap = editor.document.bitmap
        return bitmap.contains(point) ? bitmap[point] : nil
    }

    private func pixel(for event: NSEvent) -> PixelPoint {
        PixelPoint(convert(event.locationInWindow, from: nil))
    }

    // MARK: Keyboard and Edit menu

    override var acceptsFirstResponder: Bool { true }

    /// Return and Escape stamp a live shape or selection onto the picture; Delete
    /// removes it.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 {                  // Space: the Hand while it's held
            if !event.isARepeat { spaceHeld = true }
            return
        }
        guard editor.hasLiveItem else { return super.keyDown(with: event) }
        switch event.keyCode {
        case 36, 76, 53: editor.commitLive()      // Return, Enter, Escape
        case 51, 117: editor.deleteLive()         // Delete, Forward Delete
        default: super.keyDown(with: event)
        }
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 {
            spaceHeld = false
            return
        }
        super.keyUp(with: event)
    }

    /// Let go of Space if the window loses focus while it's held.
    override func resignFirstResponder() -> Bool {
        spaceHeld = false
        return super.resignFirstResponder()
    }

    // The standard Edit menu items reach these through the responder chain, so text
    // fields elsewhere keep their own Cut, Copy and Paste.

    // MARK: Text box

    /// Shows, restyles or removes the text view the Text tool types into. It sits in
    /// picture coordinates, so it zooms and scrolls with the picture.
    func updateTextView() {
        guard let rect = editor.textBoxRect, let box = editor.textBox else {
            if textView != nil {
                textView?.removeFromSuperview()
                textView = nil
                window?.makeFirstResponder(self)
            }
            return
        }
        let view = textView ?? makeTextView()
        let settings = editor.paint.settings
        let attributes = TextBoxStyle.attributes(for: settings)
        view.font = attributes[.font] as? NSFont
        view.textColor = attributes[.foregroundColor] as? NSColor
        view.typingAttributes = attributes
        view.textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: view.textStorage?.length ?? 0))
        view.drawsBackground = settings.textOpaque
        view.backgroundColor = NSColor(cgColor: settings.background.cgColor) ?? .white
        view.insertionPointColor = NSColor(cgColor: settings.foreground.cgColor) ?? .black
        if view.string != box.text { view.string = box.text }
        view.frame = rect.edges
    }

    private func makeTextView() -> NSTextView {
        let view = NSTextView(frame: .zero)
        view.isRichText = false
        view.allowsUndo = true
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.delegate = self
        textUndoManager = UndoManager()
        addSubview(view)
        textView = view
        window?.makeFirstResponder(view)
        return view
    }

    @objc func cut(_ sender: Any?) { editor.cut() }
    @objc func copy(_ sender: Any?) { editor.copy() }
    @objc func paste(_ sender: Any?) { editor.pasteFromClipboard() }
    @objc func delete(_ sender: Any?) { editor.deleteLive() }
    override func selectAll(_ sender: Any?) { editor.selectAll() }
}

extension MacCanvasView: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        editor.updateText(textView?.string ?? "")
    }

    func undoManager(for view: NSTextView) -> UndoManager? {
        textUndoManager
    }

    /// Escape stamps the text onto the picture.
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        editor.commitText()
        return true
    }
}

extension MacCanvasView: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(cut(_:)), #selector(copy(_:)): editor.hasSelection
        case #selector(delete(_:)): editor.hasLiveItem
        case #selector(paste(_:)): Clipboard.hasImage
        case #selector(selectAll(_:)): true
        default: true
        }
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
