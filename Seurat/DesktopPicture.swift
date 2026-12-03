#if os(macOS)
import AppKit
import SeuratEngine

/// Makes the picture the desktop picture on every screen.
enum DesktopPicture {
    static func set(_ bitmap: Bitmap, fillsScreen: Bool) throws {
        // The desktop keeps reading the file, so it lives in Seurat's own folder.
        // A new name each time, as macOS doesn't notice a file changing under the same name.
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true)
            .appendingPathComponent("Desktop Pictures", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let data = bitmap.flattened(onto: Color32(red: 255, green: 255, blue: 255)).pngData() else {
            throw CocoaError(.fileWriteUnknown)
        }
        let url = folder.appendingPathComponent("Seurat \(UUID().uuidString.prefix(8)).png")
        try data.write(to: url)
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: fillsScreen,
            .fillColor: NSColor.black,
        ]
        for screen in NSScreen.screens {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
        }
        // Earlier pictures are no longer shown anywhere.
        for file in old { try? FileManager.default.removeItem(at: file) }
    }
}
#endif
