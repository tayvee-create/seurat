import SeuratEngine
import SwiftUI

struct ContentView: View {
    /// Not observed here: the canvas and status bar watch the document themselves,
    /// so a stroke doesn't re-evaluate the ribbon.
    let document: SeuratDocument
    @StateObject private var editor: CanvasEditor
    @Environment(\.undoManager) private var undoManager
    @StateObject private var paint = PaintState()
    @StateObject private var status = StatusModel()
    @State private var zoom: CGFloat = 1
    @AppStorage("showsStatusBar") private var showsStatusBar = true
    @State private var showsResizeDialog = false
    @State private var importsImage = false

    init(document: SeuratDocument) {
        self.document = document
        _editor = StateObject(wrappedValue: CanvasEditor(document: document))
    }

    var body: some View {
        VStack(spacing: 0) {
            Ribbon(paint: paint, editor: editor, zoom: $zoom, showsStatusBar: $showsStatusBar,
                   showsResizeDialog: $showsResizeDialog, importsImage: $importsImage, undoManager: undoManager)
            CanvasScrollView(editor: editor, paint: paint, status: status, zoom: $zoom, undoManager: undoManager)
            if showsStatusBar {
                StatusBar(document: document, status: status, paint: paint, zoom: $zoom)
            }
        }
        .focusedSceneValue(\.zoom, $zoom)
        .sheet(isPresented: $showsResizeDialog) {
            ResizeSkewDialog(editor: editor) { showsResizeDialog = false }
        }
        // Paste from: an image file dropped in as a floating selection.
        .fileImporter(isPresented: $importsImage, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let image = Bitmap(imageData: data) {
                editor.paste(image, actionName: "Paste From")
            }
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 480)
        #endif
    }
}

/// The zoom steps used by the buttons, menu commands and status bar slider.
/// Pinch-to-zoom can land between them; the buttons always snap back onto a step.
enum Zoom {
    static let levels: [CGFloat] = [0.125, 0.25, 0.5, 1, 2, 3, 4, 5, 6, 7, 8]

    static func next(above zoom: CGFloat) -> CGFloat {
        levels.first { $0 > zoom + 0.001 } ?? levels.last!
    }

    static func previous(below zoom: CGFloat) -> CGFloat {
        levels.last { $0 < zoom - 0.001 } ?? levels.first!
    }

    static func nearestLevelIndex(to zoom: CGFloat) -> Int {
        levels.indices.min { abs(levels[$0] - zoom) < abs(levels[$1] - zoom) }!
    }

    static func label(for zoom: CGFloat) -> String {
        let percent = zoom * 100
        return percent.rounded() == percent ? "\(Int(percent))%" : String(format: "%.1f%%", percent)
    }
}

/// View-menu zoom commands, routed to the frontmost document window.
struct ZoomCommands: Commands {
    @FocusedBinding(\.zoom) private var zoom

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Zoom In") { zoom.map { zoom = Zoom.next(above: $0) } }
                .keyboardShortcut("=")
                .disabled(zoom == nil)
            Button("Zoom Out") { zoom.map { zoom = Zoom.previous(below: $0) } }
                .keyboardShortcut("-")
                .disabled(zoom == nil)
            Button("Actual Size") { zoom = 1 }
                .keyboardShortcut("0")
                .disabled(zoom == nil)
            Divider()
        }
    }
}

private struct ZoomKey: FocusedValueKey {
    typealias Value = Binding<CGFloat>
}

extension FocusedValues {
    var zoom: Binding<CGFloat>? {
        get { self[ZoomKey.self] }
        set { self[ZoomKey.self] = newValue }
    }
}
