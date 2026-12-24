import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers

/// One open picture. Holds the bitmap and turns edits into undo steps; SwiftUI's
/// DocumentGroup handles opening, saving, autosave and the dirty state.
final class SeuratDocument: ReferenceFileDocument {
    static let defaultPictureSize = (width: 640, height: 480)

    /// The size new pictures start at: the one last set in Image Properties.
    static var newPictureSize: (width: Int, height: Int) {
        get {
            let defaults = UserDefaults.standard
            let width = defaults.integer(forKey: "newPictureWidth"), height = defaults.integer(forKey: "newPictureHeight")
            return width > 0 && height > 0 ? (width, height) : defaultPictureSize
        }
        set {
            UserDefaults.standard.set(newValue.width, forKey: "newPictureWidth")
            UserDefaults.standard.set(newValue.height, forKey: "newPictureHeight")
        }
    }

    /// PNG first: new pictures are saved as PNG unless another format is picked.
    static var readableContentTypes: [UTType] { [.png, .jpeg, .gif, .bmp, .tiff, .heic] }
    static var writableContentTypes: [UTType] { readableContentTypes }

    /// Not @Published: tools mutate it in place through `edit` so a stroke doesn't
    /// copy the whole image on every mouse movement.
    private(set) var bitmap: Bitmap

    #if os(macOS)
    /// The clipboard's picture, for the next new document to start with: New from
    /// Clipboard sets it just before asking macOS for a document.
    static var pictureForNextDocument: Bitmap?
    /// The picture this new document should start with, until its window takes it.
    private var startingPicture: Bitmap?

    func takeStartingPicture() -> Bitmap? {
        defer { startingPicture = nil }
        return startingPicture
    }
    #endif

    /// A new picture: the size of the image on the clipboard if there is one (on
    /// the Mac), ready to paste into, otherwise the usual new-picture size.
    init() {
        var size = Self.newPictureSize
        #if os(macOS)
        startingPicture = Self.pictureForNextDocument
        Self.pictureForNextDocument = nil
        if let startingPicture {
            size = (startingPicture.width, startingPicture.height)
        } else if let copied = Clipboard.imagePixelSize {
            size = (min(copied.width, CanvasEditor.maximumSide), min(copied.height, CanvasEditor.maximumSide))
        }
        #endif
        bitmap = Bitmap(width: size.width, height: size.height)
    }

    required init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let size = Bitmap.pixelSize(ofImageData: data), max(size.width, size.height) > CanvasEditor.maximumSide {
            throw CocoaError(.fileReadTooLarge)
        }
        guard let bitmap = Bitmap(imageData: data) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.bitmap = bitmap
    }

    func snapshot(contentType: UTType) throws -> Bitmap {
        bitmap
    }

    func fileWrapper(snapshot: Bitmap, configuration: WriteConfiguration) throws -> FileWrapper {
        // Saves in the file's own format, or the one picked in the Save dialog.
        let type = Self.writableContentTypes.first { configuration.contentType.conforms(to: $0) } ?? .png
        guard let data = snapshot.encoded(as: type) else { throw CocoaError(.fileWriteUnknown) }
        return FileWrapper(regularFileWithContents: data)
    }

    /// What the screen needs to redraw since it last looked.
    enum PendingRedraw {
        case nothing, everything, region(PixelRect)
    }

    private var pendingRedraw = PendingRedraw.everything

    /// Goes up with every edit, so work that runs in the background (the subject
    /// finder) can tell whether the picture changed while it ran.
    private(set) var changeCount = 0

    /// An edit that may change any pixel, or the picture's size.
    func edit(_ change: (inout Bitmap) -> Void) {
        objectWillChange.send()
        changeCount += 1
        change(&bitmap)
        pendingRedraw = .everything
    }

    /// An edit that reports which pixels it changed (nil if it can't say), so the
    /// screen only redraws that part. Strokes and live shapes use this.
    func edit(changing change: (inout Bitmap) -> PixelRect?) {
        objectWillChange.send()
        changeCount += 1
        guard let region = change(&bitmap) else {
            pendingRedraw = .everything
            return
        }
        switch pendingRedraw {
        case .nothing: pendingRedraw = .region(region)
        case .region(let earlier): pendingRedraw = .region(earlier.union(region))
        case .everything: break
        }
    }

    /// Hands the canvas what to redraw, and starts tracking afresh.
    func takePendingRedraw() -> PendingRedraw {
        defer { pendingRedraw = .nothing }
        return pendingRedraw
    }

    /// Records an undo step that puts `previous` back. Undoing registers the matching
    /// redo. Each step keeps only the area that changed (see BitmapPatch), so undo
    /// history stays small even on big pictures.
    ///
    /// With `compactNow` false the step keeps the whole of `previous` until
    /// `UndoRecord.compact(against:)` is called: for a live shape or selection, which
    /// keeps changing the picture after its step is recorded.
    @discardableResult
    func registerUndo(restoring previous: Bitmap, actionName: String, undoManager: UndoManager?,
                      compactNow: Bool = true) -> UndoRecord? {
        guard let undoManager else { return nil }
        let record = UndoRecord(previous)
        if compactNow { record.compact(against: bitmap) }
        // Weak, because the undo manager keeps this handler: a strong capture would
        // make it keep itself, and with it every undo step, after the window closes.
        undoManager.registerUndo(withTarget: self) { [weak undoManager] document in
            let current = document.bitmap
            document.edit { $0 = record.restored(from: current) }
            document.registerUndo(restoring: current, actionName: actionName, undoManager: undoManager)
        }
        undoManager.setActionName(actionName)
        return record
    }
}

/// One undo step's way back to an earlier picture: the whole picture until it's
/// compacted, then just the pixels that differ.
final class UndoRecord {
    private var whole: Bitmap?
    private var patch: BitmapPatch?

    init(_ previous: Bitmap) {
        whole = previous
    }

    /// Swaps the whole picture for just what differs from `current`, which must be
    /// the picture as it stands after this step.
    func compact(against current: Bitmap) {
        guard let whole else { return }
        patch = BitmapPatch(restoring: whole, from: current)
        self.whole = nil
    }

    func restored(from current: Bitmap) -> Bitmap {
        whole ?? patch!.applied(to: current)
    }
}
