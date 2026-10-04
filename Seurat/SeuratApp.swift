import SwiftUI

@main
struct SeuratApp: App {
    #if os(macOS)
    init() {
        // Start on a blank picture, as Paint does, instead of the Open panel macOS
        // shows by default for document apps.
        UserDefaults.standard.set(false, forKey: "NSShowAppCentricOpenPanelInsteadOfUntitledFile")
    }
    #endif

    var body: some Scene {
        DocumentGroup(newDocument: { SeuratDocument() }) { file in
            ContentView(document: file.document, fileURL: file.fileURL)
        }
        .commands {
            ZoomCommands()
            FileCommands()
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 820)
        #endif
    }
}
