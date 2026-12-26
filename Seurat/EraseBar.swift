import SeuratEngine
import SwiftUI

/// Floats over the picture while the Erase Object tool is in use: what to do, and
/// the Erase button once something's marked.
struct EraseBar: View {
    @ObservedObject var editor: CanvasEditor
    @ObservedObject var paint: PaintState

    var body: some View {
        HStack(spacing: 12) {
            if let message { ProgressView().controlSize(.small); Text(message) } else { Text(hint) }
            if editor.hasMarks {
                Button("Clear", action: editor.clearMarks)
                    .help("Clear the marks without erasing (Escape)")
                    .disabled(editor.isErasing)
                Button("Erase", action: editor.eraseMarked)
                    .buttonStyle(.borderedProminent)
                    .help("Erase what's marked and fill in behind it (Return)")
                    .disabled(editor.isErasing || editor.isPickingObject)
            }
        }
        .floatingBar()
    }

    private var message: String? {
        if editor.isErasing { return "Erasing…" }
        return editor.isPickingObject ? "Finding the object…" : nil
    }

    private var hint: String {
        if editor.hasMarks {
            return ObjectPicker.isAvailable ? "Click or brush over anything it missed." : "Brush over anything you missed."
        }
        return ObjectPicker.isAvailable ? "Click what you want to erase, or brush over it." : "Brush over what you want to erase."
    }
}

extension View {
    /// The rounded bar that floats over the picture with a tool's instructions.
    func floatingBar() -> some View {
        font(.callout)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(RibbonStyle.separator))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
            .padding(16)
    }
}
