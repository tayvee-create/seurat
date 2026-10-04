#if os(macOS)
import AppKit
import SeuratEngine
import SwiftUI

/// The scrollable, zoomable drawing area on the Mac. Zoom is NSScrollView
/// magnification, so the canvas view itself always works in image pixels and the
/// layer's nearest-neighbour filter keeps every pixel a crisp square.
struct CanvasScrollView: NSViewRepresentable {
    let document: SeuratDocument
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
        scrollView.documentView = MacCanvasView(stroke: StrokeController(document: document))

        context.coordinator.observe(scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        let canvas = scrollView.documentView as! MacCanvasView
        canvas.stroke.document = document
        canvas.stroke.undoManager = undoManager
        canvas.refresh()
        if abs(scrollView.magnification - zoom) > 0.001 {
            scrollView.magnification = zoom
        }
    }

    final class Coordinator {
        var zoom: Binding<CGFloat>
        private var observer: NSObjectProtocol?

        init(zoom: Binding<CGFloat>) {
            self.zoom = zoom
        }

        /// Keeps the toolbar's zoom label in step with trackpad pinches.
        func observe(_ scrollView: NSScrollView) {
            observer = NotificationCenter.default.addObserver(
                forName: NSScrollView.didEndLiveMagnifyNotification, object: scrollView, queue: .main
            ) { [weak self] _ in
                self?.zoom.wrappedValue = scrollView.magnification
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}

/// Pins a canvas smaller than the window to the top-left, as Paint does,
/// rather than AppKit's default bottom-left.
private final class TopLeftClipView: NSClipView {
    override var isFlipped: Bool { true }
}

final class MacCanvasView: NSView {
    let stroke: StrokeController
    private var image: CGImage?

    init(stroke: StrokeController) {
        self.stroke = stroke
        super.init(frame: .zero)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    func refresh() {
        let bitmap = stroke.document.bitmap
        let size = CGSize(width: bitmap.width, height: bitmap.height)
        if frame.size != size { setFrameSize(size) }
        image = bitmap.makeCGImage()
        needsDisplay = true
    }

    override func updateLayer() {
        layer?.contents = image
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        stroke.begin(at: pixel(for: event))
    }

    override func mouseDragged(with event: NSEvent) {
        stroke.move(to: pixel(for: event))
    }

    override func mouseUp(with event: NSEvent) {
        stroke.end()
    }

    private func pixel(for event: NSEvent) -> PixelPoint {
        PixelPoint(convert(event.locationInWindow, from: nil))
    }
}

enum CanvasStyle {
    /// Paint's mid-grey workspace behind the picture.
    static let workspace = NSColor(srgbRed: 128 / 255, green: 128 / 255, blue: 128 / 255, alpha: 1)
}
#endif
