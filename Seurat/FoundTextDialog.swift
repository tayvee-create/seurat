import SwiftUI

/// The words Copy Text found in the picture, to check, tidy and copy.
struct FoundTextDialog: View {
    @State var text: String
    let dismiss: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Text in the Picture").font(.headline)
            if text.isEmpty {
                Text("Seurat couldn't find any words. Try selecting just the part with the writing, or enlarging the picture first.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("You can correct it here before copying.")
                    .foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .font(.system(size: 13))
                    .frame(minHeight: 180)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
            }
            HStack {
                if copied {
                    Label("Copied", systemImage: "checkmark").foregroundStyle(.secondary)
                }
                Spacer()
                if text.isEmpty {
                    Button("OK", action: dismiss).keyboardShortcut(.defaultAction)
                } else {
                    Button("Close", role: .cancel, action: dismiss).keyboardShortcut(.cancelAction)
                    Button("Copy Text") {
                        Clipboard.write(text: text)
                        copied = true
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 420)
        .onChange(of: text) { copied = false }
    }
}
