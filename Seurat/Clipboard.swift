import SeuratEngine
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Images on the system clipboard, so Seurat can paste from and copy to other apps.
enum Clipboard {
    static func write(_ bitmap: Bitmap) {
        let image = bitmap.makeCGImage()
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        // PNG for apps that prefer it, and an NSImage (TIFF) for everything else.
        pasteboard.writeObjects([NSImage(cgImage: image, size: NSSize(width: bitmap.width, height: bitmap.height))])
        if let png = bitmap.pngData() {
            pasteboard.setData(png, forType: .png)
        }
        #else
        UIPasteboard.general.image = UIImage(cgImage: image)
        #endif
    }

    static func write(text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    /// The clipboard's image, flattened onto white, or nil if it doesn't hold one.
    static func readImage() -> Bitmap? {
        #if os(macOS)
        guard let image = NSImage(pasteboard: NSPasteboard.general),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return Bitmap(cgImage: cgImage)
        #else
        guard let image = UIPasteboard.general.image else { return nil }
        if let cgImage = image.cgImage { return Bitmap(cgImage: cgImage) }
        return image.pngData().flatMap { Bitmap(imageData: $0) }
        #endif
    }

    /// Whether there's an image to paste, checked without reading it (which on iPad
    /// would ask permission).
    static var hasImage: Bool {
        #if os(macOS)
        NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil)
        #else
        UIPasteboard.general.hasImages
        #endif
    }
}
