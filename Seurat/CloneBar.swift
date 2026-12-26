import SeuratEngine
import SwiftUI

/// Floats over the picture while the Clone tool is in use: what to do next, and a
/// button to copy from somewhere else (the only way to with a finger).
struct CloneBar: View {
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        HStack(spacing: 12) {
            Text(hint)
            if editor.cloneSource != nil {
                Button("Pick another spot", action: editor.clearCloneSource)
                    .help("Copy from somewhere else (or right-click or Option-click the new spot)")
            }
        }
        .floatingBar()
    }

    private var hint: String {
        guard let source = editor.cloneSource else {
            #if os(macOS)
            return "Click the spot you want to copy from."
            #else
            return "Tap the spot you want to copy from."
            #endif
        }
        return source.offset == nil ? "Now brush where you want the copy." : "Keep brushing to copy more."
    }
}
