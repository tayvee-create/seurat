#if os(iOS)
import Combine
import SeuratEngine
import SwiftUI
import UIKit

/// The scrollable, zoomable drawing area on iPad. One finger or Apple Pencil draws;
/// two fingers pan and pinch. Zoom is the scroll view's transform, so the canvas view
/// always works in image pixels and the nearest-neighbour filter keeps them crisp.
struct CanvasScrollView: UIViewRepresentable {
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

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = Zoom.levels.first!
        scrollView.maximumZoomScale = Zoom.levels.last!
        scrollView.bouncesZoom = false
        scrollView.delaysContentTouches = false
        scrollView.panGestureRecognizer.minimumNumberOfTouches = 2
        scrollView.backgroundColor = CanvasStyle.workspace
        scrollView.contentInset = UIEdgeInsets(top: CanvasStyle.margin, left: CanvasStyle.margin,
                                               bottom: CanvasStyle.margin, right: CanvasStyle.margin)

        let canvas = TouchCanvasView(editor: editor)
        scrollView.addSubview(canvas)
        canvas.matchBitmapSize()
        context.coordinator.canvas = canvas
        context.coordinator.addRulers(to: scrollView)
        // The Magnifier: one zoom step in or out, keeping the tapped point in view.
        editor.onZoom = { [weak scrollView, weak canvas] zoomIn, point in
            guard let scrollView, let canvas else { return }
            let current = scrollView.zoomScale
            let target = zoomIn ? Zoom.next(above: current) : Zoom.previous(below: current)
            let size = CGSize(width: scrollView.bounds.width / target, height: scrollView.bounds.height / target)
            let centre = point.centre
            scrollView.zoom(to: CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2,
                                       width: size.width, height: size.height), animated: true)
            canvas.updateOverlay()
        }
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        // With the Hand, one finger moves the picture; otherwise it takes two.
        scrollView.panGestureRecognizer.minimumNumberOfTouches = paint.tool == .hand ? 1 : 2
        context.coordinator.zoom = $zoom
        let canvas = context.coordinator.canvas!
        editor.paint = paint
        editor.undoManager = undoManager
        editor.status = status
        canvas.status = status
        canvas.showsGrid = showsGrid
        context.coordinator.showRulers(showsRulers, in: scrollView)
        // Zoomed out, smoothing averages pixels so thin lines don't break up.
        canvas.tiles.minificationFilter = paint.settings.smoothEdges ? .linear : .nearest
        canvas.matchBitmapSize()
        if abs(scrollView.zoomScale - zoom) > 0.001 {
            scrollView.setZoomScale(zoom, animated: true)
        }
        canvas.updateOverlay()
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var zoom: Binding<CGFloat>
        var canvas: TouchCanvasView?

        init(zoom: Binding<CGFloat>) {
            self.zoom = zoom
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            canvas
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            zoom.wrappedValue = scale
        }

        /// Keeps the selection handles the same size on screen while pinching.
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            canvas?.updateOverlay()
            layOutRulers(in: scrollView)
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            layOutRulers(in: scrollView)
        }

        // MARK: Rulers

        private let horizontalRuler = RulerView(axis: .horizontal)
        private let verticalRuler = RulerView(axis: .vertical)

        func addRulers(to scrollView: UIScrollView) {
            for ruler in [horizontalRuler, verticalRuler] {
                ruler.isHidden = true
                ruler.layer.zPosition = 10
                scrollView.addSubview(ruler)
            }
        }

        /// Shows or hides the rulers, making room for them above and left of the picture.
        func showRulers(_ shows: Bool, in scrollView: UIScrollView) {
            guard horizontalRuler.isHidden == shows else { return }
            horizontalRuler.isHidden = !shows
            verticalRuler.isHidden = !shows
            let extra = shows ? RulerView.thickness : 0, margin = CanvasStyle.margin
            scrollView.contentInset = UIEdgeInsets(top: margin + extra, left: margin + extra, bottom: margin, right: margin)
            scrollView.scrollIndicatorInsets = UIEdgeInsets(top: extra, left: extra, bottom: 0, right: 0)
            layOutRulers(in: scrollView)
        }

        /// Rulers stay pinned to the top and left edges as the picture scrolls under them.
        private func layOutRulers(in scrollView: UIScrollView) {
            guard !horizontalRuler.isHidden else { return }
            let bounds = scrollView.bounds, thickness = RulerView.thickness
            horizontalRuler.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: thickness)
            verticalRuler.frame = CGRect(x: bounds.minX, y: bounds.minY + thickness, width: thickness, height: bounds.height - thickness)
            let zoom = scrollView.zoomScale
            // The picture pixel at each ruler's leading edge.
            horizontalRuler.update(start: bounds.minX / zoom, zoom: zoom)
            verticalRuler.update(start: (bounds.minY + thickness) / zoom, zoom: zoom)
        }
    }
}

final class TouchCanvasView: UIView {
    let editor: CanvasEditor
    weak var status: StatusModel?
    private var overlay: SelectionOverlay!
    private(set) var tiles: CanvasTiles!
    private var documentObserver: AnyCancellable?
    private var textView: UITextView?
    var showsGrid = false {
        didSet { if showsGrid != oldValue { updateOverlay() } }
    }

    init(editor: CanvasEditor) {
        self.editor = editor
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        tiles = CanvasTiles(in: layer)
        overlay = SelectionOverlay(in: layer)
        editor.onOverlayChange = { [weak self] in self?.updateOverlay() }
        editor.onTextBoxChange = { [weak self] in self?.updateTextView() }
        editor.onMarksChange = { [weak self] in self.map { $0.overlay.updateMarks($0.editor.marks) } }
        editor.visibleOrigin = { [weak self] in
            guard let self, let scrollView else { return PixelPoint(x: 0, y: 0) }
            let origin = convert(scrollView.bounds.origin, from: scrollView)
            return PixelPoint(x: max(Int(origin.x.rounded(.up)), 0), y: max(Int(origin.y.rounded(.up)), 0))
        }
        // Redraw whenever the picture changes (strokes, undo, paste, revert) rather
        // than waiting for SwiftUI, which doesn't update a representable whose inputs
        // haven't changed. A paste or crop can also change the picture's size.
        documentObserver = editor.document.objectWillChange.sink { [weak self] in
            self?.layer.setNeedsDisplay()
            DispatchQueue.main.async { self?.matchBitmapSize() }
        }
        // A trackpad pointer or a hovering Apple Pencil shows its position too.
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))))
        // Apple Pencil double-tap and squeeze.
        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)
        layer.setNeedsDisplay()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private var scrollView: UIScrollView? {
        superview as? UIScrollView
    }

    private var zoom: CGFloat {
        scrollView?.zoomScale ?? 1
    }

    /// Redraws the outline and handles of the live shape or selection.
    func updateOverlay() {
        let overlayShape = editor.overlayGeometry
        let screenScale = window?.screen.scale ?? 2
        overlay.update(box: overlayShape.box, handles: overlayShape.handles, path: overlayShape.path, zoom: zoom,
                       screenScale: screenScale)
        overlay.updateCanvasHandles(size: bounds.size, zoom: zoom, screenScale: screenScale)
        overlay.updateGrid(size: showsGrid ? bounds.size : nil, zoom: zoom, screenScale: screenScale)
        updateCloneSpot()
    }

    /// Marks where Clone is copying from, which follows the pointer.
    private func updateCloneSpot() {
        // The editor gets its settings just after this view is made.
        guard editor.paint != nil else { return }
        overlay.updateCloneSpot(editor.cloneSpot(for: pointer)?.centre, brush: CGFloat(editor.paint.settings.cloneSize), zoom: zoom,
                                screenScale: window?.screen.scale ?? 2)
    }

    /// The canvas size handles sit just outside the picture, so touches there
    /// belong to the canvas too.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if super.point(inside: point, with: event) { return true }
        return editor.canvasHandle(at: PixelPoint(point), tolerance: 12 / zoom) != nil
    }

    /// Core Animation calls this once per frame at most, after the change has landed.
    override func display(_ layer: CALayer) {
        tiles.show(editor.document.bitmap, redraw: editor.document.takePendingRedraw())
    }

    /// Keeps the view, and the scroll view's scrollable area, the size of the picture.
    func matchBitmapSize() {
        let bitmap = editor.document.bitmap
        let size = CGSize(width: bitmap.width, height: bitmap.height)
        guard bounds.size != size else { return }
        let scale = zoom
        bounds = CGRect(origin: .zero, size: size)
        // The view is scaled by the zoom, so place it by its centre.
        center = CGPoint(x: size.width * scale / 2, y: size.height * scale / 2)
        scrollView?.contentSize = CGSize(width: size.width * scale, height: size.height * scale)
        updateOverlay()
    }

    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: reportCursor(PixelPoint(recognizer.location(in: self)))
        default:
            status?.cursor = nil
            status?.colorUnderPointer = nil
            overlay.updateCursor(nil, zoom: zoom, screenScale: window?.screen.scale ?? 2)
            pointer = nil
            updateCloneSpot()
        }
    }

    /// Shows the pixel under the pointer in the status bar, or clears it off the
    /// image. With the colour picker, also shows the colour there.
    private func reportCursor(_ point: PixelPoint) {
        pointer = point
        let bitmap = editor.document.bitmap
        status?.cursor = bitmap.contains(point) ? point : nil
        status?.colorUnderPointer = editor.paint.tool == .pickColor ? bitmap[point] : nil
        overlay.updateCursor(editor.previewOutline(at: point), zoom: zoom, screenScale: window?.screen.scale ?? 2)
        updateCloneSpot()
    }

    /// Apple Pencil force, where 1 is an ordinary press; fingers always press fully.
    private func pressure(of touch: UITouch) -> Double {
        touch.type == .pencil ? Double(touch.force) : 1
    }

    /// With the iPad's "Only Draw with Apple Pencil" setting on, fingers don't draw.
    private func ignoresFinger(_ touch: UITouch) -> Bool {
        guard touch.type == .direct else { return false }
        if #available(iOS 17.5, *) { return UIPencilInteraction.prefersPencilOnlyDrawing }
        return false
    }

    private var ignoringTouch = false
    /// Where the pointer, or the last touch, was over the canvas.
    private var pointer: PixelPoint?

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        ignoringTouch = ignoresFinger(touch)
        guard !ignoringTouch else { return }
        // A right click from a mouse or trackpad draws with Colour 2.
        let button: PointerButton = event?.buttonMask.contains(.secondary) == true ? .secondary : .primary
        let point = PixelPoint(touch.location(in: self))
        becomeFirstResponder()
        // Fingers need more room to grab a handle than a pointer or Apple Pencil.
        let reach: CGFloat = touch.type == .direct ? 12 : 6
        editor.begin(at: point, button: button, clickCount: touch.tapCount, tolerance: reach / zoom, pressure: pressure(of: touch),
                     picksSource: event?.modifierFlags.contains(.alternate) == true)
        reportCursor(point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, !ignoringTouch else { return }
        let constrained = event?.modifierFlags.contains(.shift) == true
        // Apple Pencil reports up to 240 Hz; coalesced touches keep fast strokes smooth.
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            editor.move(to: PixelPoint(sample.location(in: self)), constrained: constrained, pressure: pressure(of: sample))
        }
        reportCursor(PixelPoint(touch.location(in: self)))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !ignoringTouch else { return }
        editor.end()
        status?.colorUnderPointer = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        editor.cancel()
        status?.colorUnderPointer = nil
    }

    // MARK: Text box

    /// Shows, restyles or removes the text view the Text tool types into. It sits in
    /// picture coordinates, so it zooms and scrolls with the picture.
    func updateTextView() {
        guard let rect = editor.textBoxRect, let box = editor.textBox else {
            textView?.removeFromSuperview()
            textView = nil
            return
        }
        let view = textView ?? makeTextView()
        let settings = editor.paint.settings
        let attributes = TextBoxStyle.attributes(for: settings)
        view.typingAttributes = attributes
        if view.text != box.text { view.text = box.text }
        view.textStorage.setAttributes(attributes, range: NSRange(location: 0, length: view.textStorage.length))
        view.backgroundColor = settings.textOpaque ? UIColor(cgColor: settings.background.cgColor) : .clear
        view.tintColor = UIColor(cgColor: settings.foreground.cgColor)
        view.frame = rect.edges
    }

    private func makeTextView() -> UITextView {
        let view = UITextView(frame: .zero)
        view.isScrollEnabled = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.autocorrectionType = .no
        view.delegate = self
        addSubview(view)
        textView = view
        view.becomeFirstResponder()
        return view
    }

    // MARK: Keyboard and Edit menu

    override var canBecomeFirstResponder: Bool { true }

    /// With a hardware keyboard, Return and Escape stamp a live shape or selection
    /// onto the picture, and Delete removes it.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if editor.hasMarks, let key = presses.first?.key {
            switch key.keyCode {
            case .keyboardReturnOrEnter, .keypadEnter, .keyboardDeleteOrBackspace, .keyboardDeleteForward: return editor.eraseMarked()
            case .keyboardEscape: return editor.clearMarks()
            default: break
            }
        }
        if editor.paint.tool == .clone, editor.cloneSource != nil, presses.first?.key?.keyCode == .keyboardEscape {
            return editor.clearCloneSource()
        }
        guard editor.hasLiveItem, let key = presses.first?.key else { return super.pressesBegan(presses, with: event) }
        switch key.keyCode {
        case .keyboardReturnOrEnter, .keypadEnter, .keyboardEscape: editor.commitLive()
        case .keyboardDeleteOrBackspace, .keyboardDeleteForward: editor.deleteLive()
        default: super.pressesBegan(presses, with: event)
        }
    }

    // ⌘X, ⌘C, ⌘V and ⌘A from a hardware keyboard, and the Edit menu.

    override func cut(_ sender: Any?) { editor.cut() }
    override func copy(_ sender: Any?) { editor.copy() }
    override func paste(_ sender: Any?) { editor.pasteFromClipboard() }
    override func delete(_ sender: Any?) { editor.deleteLive() }
    override func selectAll(_ sender: Any?) { editor.selectAll() }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        switch action {
        case #selector(cut(_:)), #selector(copy(_:)): editor.hasSelection
        case #selector(delete(_:)): editor.hasLiveItem
        case #selector(paste(_:)): Clipboard.hasImage
        case #selector(selectAll(_:)): true
        default: super.canPerformAction(action, withSender: sender)
        }
    }
}

extension TouchCanvasView: UIPencilInteractionDelegate {
    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        perform(UIPencilInteraction.preferredTapAction)
    }

    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended else { return }
        perform(UIPencilInteraction.preferredSqueezeAction)
    }

    /// Before iPadOS 17.5 only double-tap is reported.
    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        perform(UIPencilInteraction.preferredTapAction)
    }

    /// Follows what the user chose for Apple Pencil in Settings.
    private func perform(_ action: UIPencilPreferredAction) {
        switch action {
        case .switchEraser: editor.paint.toggleEraser()
        case .switchPrevious: editor.paint.switchToPreviousTool()
        default: break
        }
    }
}

extension TouchCanvasView: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        editor.updateText(textView.text)
    }
}

/// A ruler along the top or left of the picture, marked in picture pixels.
final class RulerView: UIView {
    enum Axis { case horizontal, vertical }

    static let thickness: CGFloat = 18
    private let axis: Axis
    private var start: CGFloat = 0
    private var zoom: CGFloat = 1

    init(axis: Axis) {
        self.axis = axis
        super.init(frame: .zero)
        backgroundColor = UIColor(RibbonStyle.background)
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func update(start: CGFloat, zoom: CGFloat) {
        guard start != self.start || zoom != self.zoom else { return }
        self.start = start
        self.zoom = zoom
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let length = axis == .horizontal ? bounds.width : bounds.height
        let tick = GridSpacing.step(forZoom: zoom, minimum: 6)
        let label = GridSpacing.step(forZoom: zoom, minimum: 50)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: UIColor.secondaryLabel]
        context.setStrokeColor(UIColor.secondaryLabel.cgColor)
        context.setLineWidth(1 / (window?.screen.scale ?? 2))
        let first = Int((start / CGFloat(tick)).rounded(.down)) * tick
        let last = Int(((start + length / zoom) / CGFloat(tick)).rounded(.up)) * tick
        var labels: [(String, CGFloat)] = []
        for value in stride(from: max(first, 0), through: last, by: tick) {
            let position = (CGFloat(value) - start) * zoom
            let isLabelled = value % label == 0
            if isLabelled { labels.append(("\(value)", position)) }
            let size = isLabelled ? Self.thickness : (value % (tick * 5) == 0 ? 7 : 4)
            if axis == .horizontal {
                context.move(to: CGPoint(x: position, y: Self.thickness - size))
                context.addLine(to: CGPoint(x: position, y: Self.thickness))
            } else {
                context.move(to: CGPoint(x: Self.thickness - size, y: position))
                context.addLine(to: CGPoint(x: Self.thickness, y: position))
            }
        }
        context.strokePath()
        for (text, position) in labels {
            let point = axis == .horizontal ? CGPoint(x: position + 2, y: 1) : CGPoint(x: 1, y: position + 1)
            NSAttributedString(string: text, attributes: attributes).draw(at: point)
        }
        // A hairline between ruler and picture.
        context.setStrokeColor(UIColor.separator.cgColor)
        if axis == .horizontal {
            context.move(to: CGPoint(x: 0, y: bounds.maxY))
            context.addLine(to: CGPoint(x: bounds.maxX, y: bounds.maxY))
        } else {
            context.move(to: CGPoint(x: bounds.maxX, y: 0))
            context.addLine(to: CGPoint(x: bounds.maxX, y: bounds.maxY))
        }
        context.strokePath()
    }
}

enum CanvasStyle {
    /// The gap between the picture and the edge of the workspace.
    static let margin: CGFloat = 6

    /// The soft grey workspace behind the picture, darker in dark mode.
    static let workspace = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x1E / 255, green: 0x1F / 255, blue: 0x22 / 255, alpha: 1)
            : UIColor(red: 0xDE / 255, green: 0xDE / 255, blue: 0xE1 / 255, alpha: 1)
    }
}
#endif
