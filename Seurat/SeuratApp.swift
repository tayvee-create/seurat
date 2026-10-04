import SwiftUI

@main
struct SeuratApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: { SeuratDocument() }) { file in
            ContentView(document: file.document)
        }
        .commands {
            ZoomCommands()
        }
        #if os(macOS)
        .defaultSize(width: 1280, height: 820)
        #endif
    }
}
