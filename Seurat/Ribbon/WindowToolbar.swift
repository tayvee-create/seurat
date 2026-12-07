import Combine
import SeuratEngine
import SwiftUI

/// Undo, Redo and Share in the window's title bar (the navigation bar on iPad).
/// iPad also gets a menu with the View options and picture commands that live in
/// the Mac's menu bar.
struct WindowToolbar: ToolbarContent {
    let undoManager: UndoManager?
    let picture: SharedPicture
    let actions: PictureActions
    let paint: PaintState
    @Binding var zoom: CGFloat
    let view: ViewOptions

    var body: some ToolbarContent {
        #if os(macOS)
        ToolbarItem(placement: .navigation) {
            UndoRedoButtons(undoManager: undoManager)
        }
        ToolbarItem(placement: .primaryAction) {
            ShareLink(item: picture, preview: SharePreview(picture.name))
                .help("Share")
        }
        #else
        ToolbarItemGroup(placement: .primaryAction) {
            UndoRedoButtons(undoManager: undoManager)
            ShareLink(item: picture, preview: SharePreview(picture.name))
            PictureMenu(actions: actions, paint: paint, zoom: $zoom, view: view)
        }
        #endif
    }
}

/// Undo and Redo, greyed out when there's nothing to undo or redo.
struct UndoRedoButtons: View {
    let undoManager: UndoManager?
    /// Bumped whenever the undo stack changes, since UndoManager isn't observable.
    @State private var revision = 0

    var body: some View {
        ControlGroup {
            Button { undoManager?.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .disabled(undoManager?.canUndo != true)
                .help("Undo")
            Button { undoManager?.redo() } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                .disabled(undoManager?.canRedo != true)
                .help("Redo")
        }
        .id(revision)
        .onReceive(undoChanges) { _ in revision += 1 }
    }

    private var undoChanges: some Publisher<Notification, Never> {
        let center = NotificationCenter.default
        return Publishers.MergeMany([
            Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
        ].map { center.publisher(for: $0, object: undoManager) })
    }
}

#if os(iOS)
/// iPad's View options and picture commands, which the Mac keeps in its menu bar.
private struct PictureMenu: View {
    let actions: PictureActions
    @ObservedObject var paint: PaintState
    @Binding var zoom: CGFloat
    let view: ViewOptions

    var body: some View {
        Menu {
            Section {
                Button("Zoom in", systemImage: "plus.magnifyingglass") { zoom = Zoom.next(above: zoom) }
                Button("Zoom out", systemImage: "minus.magnifyingglass") { zoom = Zoom.previous(below: zoom) }
                Button("Actual size", systemImage: "1.magnifyingglass") { zoom = 1 }
            }
            Section {
                Toggle("Rulers", isOn: view.$rulers)
                Toggle("Gridlines", isOn: view.$gridlines)
                Toggle("Status bar", isOn: view.$statusBar)
                Toggle("Smooth edges", isOn: $paint.smoothEdges)
                Toggle("Pencil pressure", isOn: $paint.settings.pressureSensitive)
                Button("Show just the picture", systemImage: "arrow.up.left.and.arrow.down.right") { view.fullScreen = true }
            }
            Section {
                Button("Image properties", systemImage: "info.circle", action: actions.showProperties)
                Button("Print", systemImage: "printer", action: actions.print)
            }
        } label: {
            Label("View and picture options", systemImage: "ellipsis.circle")
        }
    }
}
#endif
