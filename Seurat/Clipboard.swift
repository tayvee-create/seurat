import ImageIO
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

    /// The clipboard's image, upright and flattened onto white, or nil if it
    /// doesn't hold one.
    static func readImage() -> Bitmap? {
        #if os(macOS)
        // The image file's own bytes first, so its orientation tag is honoured and
        // its pixels arrive exactly; anything else through NSImage.
        let pasteboard = NSPasteboard.general
        // A file copied in Finder is pasted from the file, not the icon copied with it.
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first {
            return (try? Data(contentsOf: url)).flatMap { Bitmap(imageData: $0) }
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff, NSPasteboard.PasteboardType("public.jpeg"),
                     NSPasteboard.PasteboardType("public.heic")] {
            if let data = pasteboard.data(forType: type), let bitmap = Bitmap(imageData: data) { return bitmap }
        }
        guard let image = NSImage(pasteboard: pasteboard),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return Bitmap(cgImage: cgImage)
        #else
        guard let image = UIPasteboard.general.image else { return nil }
        // A UIImage's pixels can be stored turned, with the turn in imageOrientation.
        if let cgImage = image.cgImage { return Bitmap(cgImage: cgImage, orientation: CGImagePropertyOrientation(image.imageOrientation)) }
        return image.pngData().flatMap { Bitmap(imageData: $0) }
        #endif
    }

    #if os(macOS)
    /// The size in pixels of the image on the clipboard, if there is one, read
    /// without decoding it. A file copied in Finder counts by its own size if it's
    /// a picture (not by the icon Finder copies with it), and not at all otherwise.
    static var imagePixelSize: (width: Int, height: Int)? {
        let pasteboard = NSPasteboard.general
        func size(of source: CGImageSource?) -> (width: Int, height: Int)? {
            guard let source, let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  var width = properties[kCGImagePropertyPixelWidth] as? Int,
                  var height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { return nil }
            // Orientations 5 to 8 are turned a quarter, so the picture is the other way round.
            if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation >= 5 { swap(&width, &height) }
            return (width, height)
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first {
            return size(of: CGImageSourceCreateWithURL(url as CFURL, nil))
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff, NSPasteboard.PasteboardType("public.jpeg"),
                     NSPasteboard.PasteboardType("public.heic")] {
            if let data = pasteboard.data(forType: type), let found = size(of: CGImageSourceCreateWithData(data as CFData, nil)) {
                return found
            }
        }
        return nil
    }
    #endif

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

#if os(iOS)
extension CGImagePropertyOrientation {
    /// The same turn or mirror as UIKit's orientation.
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
#endif
