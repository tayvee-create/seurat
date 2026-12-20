import Combine
import SeuratEngine
import SwiftUI

/// Undo and Redo side by side, greyed out when there's nothing to undo or redo.
struct UndoRedoButtons: View {
    let undoManager: UndoManager?
    let document: SeuratDocument
    /// Bumped whenever the undo stack may have changed, since UndoManager isn't observable.
    @State private var revision = 0

    var body: some View {
        HStack(spacing: ToolbarMetrics.gap) {
            ToolbarButton(title: "Undo", systemImage: "arrow.uturn.backward", isEnabled: undoManager?.canUndo == true) {
                undoManager?.undo()
            }
            ToolbarButton(title: "Redo", systemImage: "arrow.uturn.forward", isEnabled: undoManager?.canRedo == true) {
                undoManager?.redo()
            }
        }
        .id(revision)
        .onReceive(undoChanges) { _ in revision += 1 }
    }

    /// The undo manager's own notifications, plus every change to the picture: Revert
    /// clears the undo stack without any undo notification. A change to the picture
    /// is announced just before it lands, so the check waits a turn of the run loop.
    private var undoChanges: some Publisher<Void, Never> {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange]
        // With no undo manager, listen to none rather than to every window's.
        let notifications = undoManager.map { manager in
            Publishers.MergeMany(names.map { center.publisher(for: $0, object: manager) }).map { _ in () }.eraseToAnyPublisher()
        } ?? Empty().eraseToAnyPublisher()
        return notifications
            .merge(with: document.objectWillChange.receive(on: DispatchQueue.main).map { _ in () })
    }
}

/// The start of the paint toolbar, in two rows like the Image group: Undo and Redo
/// over Share and, on iPad, a menu with the View options and picture commands
/// (which the Mac keeps in its menu bar), or on the Mac in full screen, the way out.
struct PictureButtons: View {
    let undoManager: UndoManager?
    let document: SeuratDocument
    let picture: SharedPicture
    let actions: PictureActions
    let paint: PaintState
    @Binding var zoom: CGFloat
    let view: ViewOptions

    var body: some View {
        VStack(alignment: .leading, spacing: ToolbarMetrics.gap) {
            UndoRedoButtons(undoManager: undoManager, document: document)
            HStack(spacing: ToolbarMetrics.gap) {
                shareButton
                #if os(iOS)
                PictureMenu(actions: actions, paint: paint, zoom: $zoom, view: view)
                #else
                ExitFullScreenButton()
                #endif
            }
        }
    }

    private var shareButton: some View {
        ShareLink(item: picture, preview: SharePreview(picture.name)) {
            ToolbarSymbol(name: "square.and.arrow.up")
                .frame(width: ToolbarMetrics.button, height: ToolbarMetrics.button)
                .ribbonHighlight()
        }
        .buttonStyle(.plain)
        .help("Share")
    }
}

#if os(macOS)
/// Shown while the window is full screen. With the menu bar set to always show,
/// macOS hides a full-screen window's title bar, buttons and all, so this is the
/// one-click way back.
private struct ExitFullScreenButton: View {
    @State private var window: NSWindow?
    @State private var isFullScreen = false

    var body: some View {
        HStack(spacing: 0) {
            if isFullScreen {
                ToolbarButton(title: "Exit full screen", systemImage: "arrow.down.right.and.arrow.up.left") {
                    window?.toggleFullScreen(nil)
                }
            }
        }
        .background(WindowReader { window in
            self.window = window
            isFullScreen = window?.styleMask.contains(.fullScreen) ?? false
        })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            if note.object as? NSWindow === window { isFullScreen = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { note in
            if note.object as? NSWindow === window { isFullScreen = false }
        }
    }
}

/// Reports the window a view is in, and again if it moves to another.
private struct WindowReader: NSViewRepresentable {
    let onChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: NSView {
        var onChange: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // After this layout pass, as it changes SwiftUI state.
            DispatchQueue.main.async { [weak self] in self?.onChange?(self?.window) }
        }
    }
}
#endif

#if os(iOS)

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
