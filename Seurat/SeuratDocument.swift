import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers

/// One open picture. Holds the bitmap and turns edits into undo steps; SwiftUI's
/// DocumentGroup handles opening, saving, autosave and the dirty state.
final class SeuratDocument: ReferenceFileDocument {
    static let newPictureSize = (width: 640, height: 480)

    /// PNG first: new pictures are saved as PNG unless another format is picked.
    static var readableContentTypes: [UTType] { [.png, .jpeg, .bmp, .gif, .tiff, .heic] }
    static var writableContentTypes: [UTType] { [.png, .jpeg, .bmp, .gif, .tiff] }

    /// Not @Published: tools mutate it in place through `edit` so a stroke doesn't
    /// copy the whole image on every mouse movement.
    private(set) var bitmap: Bitmap

    init() {
        bitmap = Bitmap(width: Self.newPictureSize.width, height: Self.newPictureSize.height)
    }

    required init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let bitmap = Bitmap(imageData: data) else {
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

    func edit(_ change: (inout Bitmap) -> Void) {
        objectWillChange.send()
        change(&bitmap)
    }

    /// Records an undo step that puts `previous` back. Undoing registers the matching
    /// redo, so each step is a whole-image swap. Fine at classic sizes; revisit with
    /// dirty-rect snapshots if memory becomes a problem.
    func registerUndo(restoring previous: Bitmap, actionName: String, undoManager: UndoManager?) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { document in
            let current = document.bitmap
            document.edit { $0 = previous }
            document.registerUndo(restoring: current, actionName: actionName, undoManager: undoManager)
        }
        undoManager.setActionName(actionName)
    }
}
