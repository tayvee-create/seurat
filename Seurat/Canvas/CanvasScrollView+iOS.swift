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
        canvas.status = status
        // Zoomed out, smoothing averages pixels so thin lines don't break up.
        canvas.layer.minificationFilter = paint.settings.smoothEdges ? .linear : .nearest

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
    weak var status: StatusModel?

    init(stroke: StrokeController) {
        self.stroke = stroke
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .nearest
        // A trackpad pointer or a hovering Apple Pencil shows its position too.
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))))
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

    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed: reportCursor(PixelPoint(recognizer.location(in: self)))
        default: status?.cursor = nil
        }
    }

    /// Shows the pixel under the pointer in the status bar, or clears it off the image.
    private func reportCursor(_ point: PixelPoint) {
        status?.cursor = stroke.document.bitmap.contains(point) ? point : nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // A right click from a mouse or trackpad draws with Colour 2.
        let button: PointerButton = event?.buttonMask.contains(.secondary) == true ? .secondary : .primary
        let point = PixelPoint(touch.location(in: self))
        stroke.begin(at: point, button: button)
        reportCursor(point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let constrained = event?.modifierFlags.contains(.shift) == true
        // Apple Pencil reports up to 240 Hz; coalesced touches keep fast strokes smooth.
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            stroke.move(to: PixelPoint(sample.location(in: self)), constrained: constrained)
        }
        reportCursor(PixelPoint(touch.location(in: self)))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        stroke.end()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        stroke.cancel()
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
