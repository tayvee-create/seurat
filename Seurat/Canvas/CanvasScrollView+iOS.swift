#if os(iOS)
import Combine
import SeuratEngine
import SwiftUI
import UIKit

/// The scrollable, zoomable drawing area on iPad. One finger or Apple Pencil draws;
/// two fingers pan and pinch. Zoom is the scroll view's transform, so the canvas view
/// always works in image pixels and the nearest-neighbour filter keeps them crisp.
struct CanvasScrollView: UIViewRepresentable {
    let document: SeuratDocument
    let paint: PaintState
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

        let canvas = TouchCanvasView(stroke: StrokeController(document: document, paint: paint))
        scrollView.addSubview(canvas)
        context.coordinator.canvas = canvas
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        let canvas = context.coordinator.canvas!
        canvas.show(document)
        canvas.stroke.paint = paint
        canvas.stroke.undoManager = undoManager

        let bitmap = document.bitmap
        let size = CGSize(width: bitmap.width, height: bitmap.height)
        if canvas.bounds.size != size {
            scrollView.zoomScale = 1
            canvas.frame = CGRect(origin: .zero, size: size)
            scrollView.contentSize = size
        }
        if abs(scrollView.zoomScale - zoom) > 0.001 {
            scrollView.setZoomScale(zoom, animated: true)
        }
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
    }
}

final class TouchCanvasView: UIView {
    let stroke: StrokeController

    init(stroke: StrokeController) {
        self.stroke = stroke
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private var documentObserver: AnyCancellable?

    /// Redraws whenever the document changes — strokes, undo, redo or revert — rather
    /// than waiting for SwiftUI, which doesn't update a representable whose inputs
    /// haven't changed.
    func show(_ document: SeuratDocument) {
        guard documentObserver == nil || stroke.document !== document else { return }
        stroke.document = document
        documentObserver = document.objectWillChange.sink { [weak self] in self?.layer.setNeedsDisplay() }
        layer.setNeedsDisplay()
    }

    /// Core Animation calls this once per frame at most, after the change has landed.
    override func display(_ layer: CALayer) {
        layer.contents = stroke.document.bitmap.makeCGImage()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // A right click from a mouse or trackpad draws with the background colour.
        let button: PointerButton = event?.buttonMask.contains(.secondary) == true ? .secondary : .primary
        stroke.begin(at: PixelPoint(touch.location(in: self)), button: button)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let constrained = event?.modifierFlags.contains(.shift) == true
        // Apple Pencil reports up to 240 Hz; coalesced touches keep fast strokes smooth.
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            stroke.move(to: PixelPoint(sample.location(in: self)), constrained: constrained)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        stroke.end()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        stroke.cancel()
    }
}

enum CanvasStyle {
    /// Paint's mid-grey workspace behind the picture.
    static let workspace = UIColor(red: 128 / 255, green: 128 / 255, blue: 128 / 255, alpha: 1)
}
#endif
