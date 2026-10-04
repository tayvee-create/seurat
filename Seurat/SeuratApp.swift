import SwiftUI

@main
struct SeuratApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: { SeuratDocument() }) { file in
            ContentView(document: file.document)
        }
    }
}
