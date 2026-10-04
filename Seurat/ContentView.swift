import SwiftUI

struct ContentView: View {
    @ObservedObject var document: SeuratDocument
    @Environment(\.undoManager) private var undoManager
    @StateObject private var paint = PaintState()
    @State private var zoom: CGFloat = 1

    var body: some View {
        HStack(spacing: 0) {
            ToolPanel(paint: paint)
            Divider()
            CanvasScrollView(document: document, paint: paint, zoom: $zoom, undoManager: undoManager)
        }
        .ignoresSafeArea(edges: .bottom)
        .toolbar {
            #if os(iOS)
            // The Mac has these in the Edit menu; iPad needs them on screen.
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("Undo", systemImage: "arrow.uturn.backward") { undoManager?.undo() }
                Button("Redo", systemImage: "arrow.uturn.forward") { undoManager?.redo() }
            }
            #endif
            ToolbarItemGroup {
                Button("Zoom Out", systemImage: "minus.magnifyingglass") { zoom = Zoom.previous(below: zoom) }
                    .keyboardShortcut("-")
                    .disabled(zoom <= Zoom.levels.first!)
                Text(Zoom.label(for: zoom))
                    .monospacedDigit()
                    .frame(minWidth: 44)
                Button("Zoom In", systemImage: "plus.magnifyingglass") { zoom = Zoom.next(above: zoom) }
                    .keyboardShortcut("=")
                    .disabled(zoom >= Zoom.levels.last!)
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 400)
        #endif
    }
}

/// Classic Paint's zoom steps. Pinch-to-zoom can land between them; the buttons
/// always snap back onto a step.
enum Zoom {
    static let levels: [CGFloat] = [1, 2, 4, 6, 8]

    static func next(above zoom: CGFloat) -> CGFloat {
        levels.first { $0 > zoom + 0.01 } ?? levels.last!
    }

    static func previous(below zoom: CGFloat) -> CGFloat {
        levels.last { $0 < zoom - 0.01 } ?? levels.first!
    }

    static func label(for zoom: CGFloat) -> String {
        "\(Int((zoom * 100).rounded()))%"
    }
}
