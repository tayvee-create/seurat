import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    /// Not observed here: the canvas and status bar watch the document themselves,
    /// so a stroke doesn't re-evaluate the ribbon.
    let document: SeuratDocument
    /// Where the picture is saved, if it has been: for its name and Image Properties.
    let fileURL: URL?
    @StateObject private var editor: CanvasEditor
    @Environment(\.undoManager) private var undoManager
    @StateObject private var paint = PaintState()
    @StateObject private var status = StatusModel()
    @State private var zoom: CGFloat = 1
    @AppStorage("showsStatusBar") private var showsStatusBar = true
    @AppStorage("showsGridlines") private var showsGridlines = false
    @AppStorage("showsRulers") private var showsRulers = false
    @AppStorage(AppLayout.storageKey) private var layout = AppLayout.standard
    @State private var isFullScreen = false
    @State private var showsResizeDialog = false
    @State private var showsProperties = false
    @State private var showsJPEGExport = false
    @State private var choosesDesktopFit = false
    @State private var desktopProblem: String?
    @State private var importsImage = false
    #if os(macOS)
    @State private var fullScreenWindow = FullScreenWindow()
    #endif

    init(document: SeuratDocument, fileURL: URL?) {
        self.document = document
        self.fileURL = fileURL
        _editor = StateObject(wrappedValue: CanvasEditor(document: document))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !isFullScreen {
                switch layout {
                case .ribbon:
                    Ribbon(paint: paint, editor: editor, zoom: $zoom, view: viewOptions,
                           showsResizeDialog: $showsResizeDialog, importsImage: $importsImage, undoManager: undoManager,
                           picture: picture, actions: actions)
                case .sidePanel:
                    ColourBar(paint: paint, editor: editor, undoManager: undoManager, picture: picture, actions: actions)
                }
            }
            HStack(spacing: 0) {
                if layout == .sidePanel && !isFullScreen {
                    ToolPanel(paint: paint, editor: editor, showsResizeDialog: $showsResizeDialog, importsImage: $importsImage)
                }
                CanvasScrollView(editor: editor, paint: paint, status: status, zoom: $zoom, undoManager: undoManager,
                                 showsGrid: showsGridlines, showsRulers: showsRulers && !isFullScreen)
                    .onDrop(of: [.image, .fileURL], isTargeted: nil, perform: drop)
            }
            if showsStatusBar && !isFullScreen {
                StatusBar(document: document, status: status, paint: paint, zoom: $zoom, fileType: fileType)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isFullScreen {
                Button("Exit Full Screen") { isFullScreen = false }
                    .keyboardShortcut(.cancelAction)
                    .padding(10)
            }
        }
        .onChange(of: isFullScreen) { _, isFullScreen in
            #if os(macOS)
            fullScreenWindow.set(isFullScreen) { self.isFullScreen = false }
            #endif
        }
        #if os(iOS)
        .toolbar(isFullScreen ? .hidden : .automatic, for: .navigationBar)
        .statusBarHidden(isFullScreen)
        #endif
        .focusedSceneValue(\.zoom, $zoom)
        .focusedSceneValue(\.pictureActions, actions)
        .focusedSceneValue(\.fullScreen, $isFullScreen)
        .focusedSceneValue(\.smoothEdges, $paint.smoothEdges)
        .alert("No subject found", isPresented: Binding { editor.subjectProblem != nil } set: { if !$0 { editor.subjectProblem = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(editor.subjectProblem ?? "")
        }
        .sheet(isPresented: $showsResizeDialog) {
            ResizeSkewDialog(editor: editor) { showsResizeDialog = false }
        }
        .sheet(isPresented: Binding { editor.foundText != nil } set: { if !$0 { editor.foundText = nil } }) {
            FoundTextDialog(text: editor.foundText ?? "") { editor.foundText = nil }
        }
        #if os(macOS)
        .confirmationDialog("Set as desktop picture?", isPresented: $choosesDesktopFit) {
            Button("Fill Screen") { setDesktopPicture(fillsScreen: true) }
            Button("Fit to Screen") { setDesktopPicture(fillsScreen: false) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Fill Screen covers the whole screen, trimming the edges if the shapes differ. Fit to Screen shows all of the picture, with black bars if needed. It's set on every screen.")
        }
        .alert("Couldn't set the desktop picture", isPresented: Binding { desktopProblem != nil } set: { if !$0 { desktopProblem = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(desktopProblem ?? "")
        }
        #endif
        .sheet(isPresented: $showsJPEGExport) {
            ExportJPEGDialog(bitmap: document.bitmap, name: pictureName) { showsJPEGExport = false }
        }
        .sheet(isPresented: $showsProperties) {
            ImagePropertiesDialog(editor: editor, fileURL: fileURL) { showsProperties = false }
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

    /// The format the picture saves in: its file's own, or PNG while it's new.
    private var fileType: UTType {
        guard let url = fileURL, let type = UTType(filenameExtension: url.pathExtension) else { return .png }
        return SeuratDocument.writableContentTypes.first { type.conforms(to: $0) } ?? .png
    }

    private var viewOptions: ViewOptions {
        ViewOptions(statusBar: $showsStatusBar, gridlines: $showsGridlines, rulers: $showsRulers, fullScreen: $isFullScreen)
    }

    private var picture: SharedPicture {
        SharedPicture(document: document, name: pictureName)
    }

    private var pictureName: String {
        fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
    }

    private var actions: PictureActions {
        PictureActions(print: { [document, pictureName] in PicturePrinter.print(document.bitmap, name: pictureName) },
                       showProperties: { showsProperties = true },
                       exportJPEG: { showsJPEGExport = true },
                       setDesktopPicture: { choosesDesktopFit = true })
    }

    #if os(macOS)
    private func setDesktopPicture(fillsScreen: Bool) {
        do {
            try DesktopPicture.set(document.bitmap, fillsScreen: fillsScreen)
        } catch {
            desktopProblem = error.localizedDescription
        }
    }
    #endif

    /// An image dragged in from Finder, Photos or another app is pasted as a floating
    /// selection, ready to move into place.
    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        let editor = editor
        func paste(_ data: Data?) {
            guard let data, let image = Bitmap(imageData: data) else { return }
            DispatchQueue.main.async { editor.paste(image, actionName: "Drop") }
        }
        if let type = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) {
            provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in paste(data) }
            return true
        }
        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                paste(try? Data(contentsOf: url))
            }
            return true
        }
        return false
    }
}

/// The View tab's show-or-hide options.
struct ViewOptions {
    @Binding var statusBar: Bool
    @Binding var gridlines: Bool
    @Binding var rulers: Bool
    @Binding var fullScreen: Bool
}

#if os(macOS)
/// Full screen shows just the picture: the window goes full screen too, unless it
/// already was, and leaving the Mac's full screen leaves ours.
final class FullScreenWindow {
    private weak var window: NSWindow?
    private var enteredWindowFullScreen = false
    private var observer: NSObjectProtocol?

    func set(_ isFullScreen: Bool, onExit: @escaping () -> Void) {
        if isFullScreen {
            guard let window = NSApp.keyWindow else { return }
            self.window = window
            if !window.styleMask.contains(.fullScreen) {
                enteredWindowFullScreen = true
                window.toggleFullScreen(nil)
            }
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didExitFullScreenNotification,
                                                              object: window, queue: .main) { _ in onExit() }
        } else {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            if enteredWindowFullScreen, let window, window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
            enteredWindowFullScreen = false
        }
    }
}
#endif

/// The zoom steps used by the buttons, menu commands and status bar slider.
/// Pinch-to-zoom can land between them; the buttons always snap back onto a step.
enum Zoom {
    static let levels: [CGFloat] = [0.125, 0.25, 0.5, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 20]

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

/// The View menu: zoom, which layout to use, and the View tab's show-or-hide
/// options (the side-panel layout has no View tab, so this is where they live).
/// Routed to the frontmost document window.
struct ZoomCommands: Commands {
    @FocusedBinding(\.zoom) private var zoom
    @FocusedBinding(\.fullScreen) private var fullScreen
    @FocusedBinding(\.smoothEdges) private var smoothEdges
    @AppStorage(AppLayout.storageKey) private var layout = AppLayout.standard
    @AppStorage("showsStatusBar") private var showsStatusBar = true
    @AppStorage("showsGridlines") private var showsGridlines = false
    @AppStorage("showsRulers") private var showsRulers = false

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Picker("Layout", selection: $layout) {
                ForEach(AppLayout.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            Divider()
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
            Toggle("Rulers", isOn: $showsRulers)
            Toggle("Gridlines", isOn: $showsGridlines)
            Toggle("Status Bar", isOn: $showsStatusBar)
            Toggle("Smooth Edges", isOn: Binding { smoothEdges ?? true } set: { smoothEdges = $0 })
                .disabled(smoothEdges == nil)
            Divider()
            Button("Show Just the Picture") { fullScreen = true }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(fullScreen == nil)
            Divider()
        }
    }
}

private struct ZoomKey: FocusedValueKey {
    typealias Value = Binding<CGFloat>
}

private struct FullScreenKey: FocusedValueKey {
    typealias Value = Binding<Bool>
}

private struct SmoothEdgesKey: FocusedValueKey {
    typealias Value = Binding<Bool>
}

extension FocusedValues {
    var fullScreen: Binding<Bool>? {
        get { self[FullScreenKey.self] }
        set { self[FullScreenKey.self] = newValue }
    }

    var smoothEdges: Binding<Bool>? {
        get { self[SmoothEdgesKey.self] }
        set { self[SmoothEdgesKey.self] = newValue }
    }

    var zoom: Binding<CGFloat>? {
        get { self[ZoomKey.self] }
        set { self[ZoomKey.self] = newValue }
    }
}
