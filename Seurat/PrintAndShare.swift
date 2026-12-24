import SeuratEngine
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The picture for the Share button: a PNG made from the document as it is when
/// the share happens, not when the button was drawn.
struct SharedPicture: Transferable {
    let document: SeuratDocument
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { picture in
            await MainActor.run { picture.document.bitmap.pngData() } ?? Data()
        }
        .suggestedFileName { "\($0.name).png" }
    }
}

/// Prints the picture, shrunk to fit the page if it's too big, and centred.
enum PicturePrinter {
    static func print(_ bitmap: Bitmap, name: String) {
        let image = bitmap.makeCGImage()
        #if os(macOS)
        let size = NSSize(width: bitmap.width, height: bitmap.height)
        let view = NSImageView(frame: NSRect(origin: .zero, size: size))
        view.image = NSImage(cgImage: image, size: size)
        view.imageScaling = .scaleProportionallyUpOrDown
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        info.orientation = bitmap.width > bitmap.height ? .landscape : .portrait
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = name
        if let window = NSApp.keyWindow {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
        #else
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.jobName = name
        info.outputType = .photo
        info.orientation = bitmap.width > bitmap.height ? .landscape : .portrait
        controller.printInfo = info
        controller.printingItem = UIImage(cgImage: image)
        controller.present(animated: true)
        #endif
    }
}

/// Save As, Print and Image Properties in the menus (File on the Mac), sent to the
/// frontmost picture window.
struct FileCommands: Commands {
    @FocusedValue(\.pictureActions) private var actions

    var body: some Commands {
        #if os(macOS)
        CommandGroup(after: .newItem) {
            Button("New from Clipboard", action: newFromClipboard)
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        // The standard document commands, rebuilt so Save As sits right under Save
        // (macOS normally hides it behind the Option key). Each goes to the
        // frontmost document through the responder chain.
        CommandGroup(replacing: .saveItem) {
            documentCommand("Save", #selector(NSDocument.save(_:)), key: "s")
            documentCommand("Save As…", #selector(NSDocument.saveAs(_:)), key: "s", modifiers: [.command, .option, .shift])
            documentCommand("Duplicate", #selector(NSDocument.duplicate(_:)), key: "s", modifiers: [.command, .shift])
            documentCommand("Rename…", #selector(NSDocument.rename(_:)))
            documentCommand("Move To…", #selector(NSDocument.move(_:)))
            Menu("Revert To") {
                documentCommand("Last Saved Version", #selector(NSDocument.revertToSaved(_:)))
                documentCommand("Browse All Versions…", #selector(NSDocument.browseVersions(_:)))
            }
            .disabled(actions == nil)
        }
        #endif
        CommandGroup(replacing: .printItem) {
            Button("Export as JPEG…") { actions?.exportJPEG() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(actions == nil)
            #if os(macOS)
            Button("Set as Desktop Picture…") { actions?.setDesktopPicture() }
                .disabled(actions == nil)
            #endif
            Divider()
            Button("Image Properties…") { actions?.showProperties() }
                .keyboardShortcut("e")
                .disabled(actions == nil)
            Button("Print…") { actions?.print() }
                .keyboardShortcut("p")
                .disabled(actions == nil)
        }
    }

    #if os(macOS)
    /// Opens the clipboard's picture, such as a screenshot just taken, in a window of
    /// its own.
    private func newFromClipboard() {
        // The size first: a huge image could run out of memory while decoding.
        let isTooBig = Clipboard.imagePixelSize.map { max($0.width, $0.height) > CanvasEditor.maximumSide } ?? false
        guard !isTooBig, let picture = Clipboard.readImage() else {
            let alert = NSAlert()
            alert.messageText = isTooBig ? "The picture on the clipboard is too big" : "There's no picture on the clipboard"
            alert.informativeText = isTooBig
                ? "Seurat can open pictures up to \(CanvasEditor.maximumSide.formatted()) pixels wide or tall."
                : "Copy a picture first, or take a screenshot with Control-Shift-Command-4, then try again."
            alert.runModal()
            return
        }
        SeuratDocument.pictureForNextDocument = picture
        NSDocumentController.shared.newDocument(nil)
    }

    @ViewBuilder
    private func documentCommand(_ title: String, _ action: Selector, key: KeyEquivalent? = nil,
                                 modifiers: EventModifiers = .command) -> some View {
        let button = Button(title) { NSApp.sendAction(action, to: nil, from: nil) }
            .disabled(actions == nil)
        if let key {
            button.keyboardShortcut(key, modifiers: modifiers)
        } else {
            button
        }
    }
    #endif
}

/// What the menu commands can do to the frontmost picture.
struct PictureActions {
    let print: () -> Void
    let showProperties: () -> Void
    let exportJPEG: () -> Void
    let setDesktopPicture: () -> Void
}

private struct PictureActionsKey: FocusedValueKey {
    typealias Value = PictureActions
}

extension FocusedValues {
    var pictureActions: PictureActions? {
        get { self[PictureActionsKey.self] }
        set { self[PictureActionsKey.self] = newValue }
    }
}
