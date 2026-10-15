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
        // macOS hides Save As behind the Option key; Paint users expect it in the
        // File menu. The panel lets you pick a new name, place and file format.
        CommandGroup(after: .saveItem) {
            Button("Save As…") {
                NSApp.sendAction(#selector(NSDocument.saveAs(_:)), to: nil, from: nil)
            }
            .keyboardShortcut("s", modifiers: [.command, .option, .shift])
            .disabled(actions == nil)
        }
        #endif
        CommandGroup(replacing: .printItem) {
            Button("Image Properties…") { actions?.showProperties() }
                .keyboardShortcut("e")
                .disabled(actions == nil)
            Button("Print…") { actions?.print() }
                .keyboardShortcut("p")
                .disabled(actions == nil)
        }
    }
}

/// What the menu commands can do to the frontmost picture.
struct PictureActions {
    let print: () -> Void
    let showProperties: () -> Void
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
