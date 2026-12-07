import Combine
import SeuratEngine
import SwiftUI

/// Undo, Redo and Share in the Mac window's title bar. iPad keeps them in the
/// paint toolbar instead (navigation-bar items kept vanishing there).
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
/// iPad's end of the paint toolbar: Undo, Redo, Share and a menu with the View
/// options and picture commands, which the Mac keeps in its title and menu bars.
struct PictureButtons: View {
    let undoManager: UndoManager?
    let picture: SharedPicture
    let actions: PictureActions
    let paint: PaintState
    @Binding var zoom: CGFloat
    let view: ViewOptions

    var body: some View {
        HStack(spacing: ToolbarMetrics.gap) {
            UndoRedoButtons(undoManager: undoManager)
                .labelStyle(.iconOnly)
                .fixedSize()
            ShareLink(item: picture, preview: SharePreview(picture.name)) {
                ToolbarSymbol(name: "square.and.arrow.up")
                    .frame(width: ToolbarMetrics.button, height: ToolbarMetrics.button)
                    .ribbonHighlight()
            }
            .buttonStyle(.plain)
            PictureMenu(actions: actions, paint: paint, zoom: $zoom, view: view)
        }
    }
}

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
            ToolbarSymbol(name: "ellipsis.circle")
                .frame(width: ToolbarMetrics.button, height: ToolbarMetrics.button)
                .ribbonHighlight()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("View and picture options")
    }
}
#endif
