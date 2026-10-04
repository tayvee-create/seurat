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
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        let canvas = context.coordinator.canvas!
        editor.paint = paint
        editor.undoManager = undoManager
        editor.status = status
        canvas.status = status
        // Zoomed out, smoothing averages pixels so thin lines don't break up.
        canvas.layer.minificationFilter = paint.settings.smoothEdges ? .linear : .nearest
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
        }
    }
}

final class TouchCanvasView: UIView {
    let editor: CanvasEditor
    weak var status: StatusModel?
    private var overlay: SelectionOverlay!
    private var documentObserver: AnyCancellable?
    private var textView: UITextView?

    init(editor: CanvasEditor) {
        self.editor = editor
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        overlay = SelectionOverlay(in: layer)
        editor.onOverlayChange = { [weak self] in self?.updateOverlay() }
        editor.onTextBoxChange = { [weak self] in self?.updateTextView() }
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
        overlay.update(box: overlayShape.box, handles: overlayShape.handles, path: overlayShape.path, zoom: zoom,
                       screenScale: window?.screen.scale ?? 2)
    }

    /// Core Animation calls this once per frame at most, after the change has landed.
    override func display(_ layer: CALayer) {
        layer.contents = editor.document.bitmap.makeCGImage()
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
        }
    }

    /// Shows the pixel under the pointer in the status bar, or clears it off the
    /// image. With the colour picker, also shows the colour there.
    private func reportCursor(_ point: PixelPoint) {
        let bitmap = editor.document.bitmap
        status?.cursor = bitmap.contains(point) ? point : nil
        status?.colorUnderPointer = editor.paint.tool == .pickColor ? bitmap[point] : nil
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // A right click from a mouse or trackpad draws with Colour 2.
        let button: PointerButton = event?.buttonMask.contains(.secondary) == true ? .secondary : .primary
        let point = PixelPoint(touch.location(in: self))
        becomeFirstResponder()
        // Fingers need more room to grab a handle than a pointer or Apple Pencil.
        let reach: CGFloat = touch.type == .direct ? 12 : 6
        editor.begin(at: point, button: button, clickCount: touch.tapCount, tolerance: reach / zoom)
        reportCursor(point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let constrained = event?.modifierFlags.contains(.shift) == true
        // Apple Pencil reports up to 240 Hz; coalesced touches keep fast strokes smooth.
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            editor.move(to: PixelPoint(sample.location(in: self)), constrained: constrained)
        }
        reportCursor(PixelPoint(touch.location(in: self)))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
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

extension TouchCanvasView: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        editor.updateText(textView.text)
    }
}

enum CanvasStyle {
    /// The gap between the picture and the edge of the workspace.
    static let margin: CGFloat = 6

    /// The soft blue-grey workspace behind the picture, darker in dark mode.
    static let workspace = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x1E / 255, green: 0x1F / 255, blue: 0x22 / 255, alpha: 1)
            : UIColor(red: 0xC9 / 255, green: 0xD3 / 255, blue: 0xE2 / 255, alpha: 1)
    }
}
#endif
