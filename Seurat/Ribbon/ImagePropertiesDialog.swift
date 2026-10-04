import SeuratEngine
import SwiftUI

/// Image Properties, as in Paint: details of the file, and the picture's size in
/// pixels. Changing the size crops or extends the canvas from the top-left, and
/// new pictures start at the size last chosen here.
struct ImagePropertiesDialog: View {
    let editor: CanvasEditor
    let fileURL: URL?
    let dismiss: () -> Void

    @State private var width: Int
    @State private var height: Int

    init(editor: CanvasEditor, fileURL: URL?, dismiss: @escaping () -> Void) {
        self.editor = editor
        self.fileURL = fileURL
        self.dismiss = dismiss
        _width = State(initialValue: editor.document.bitmap.width)
        _height = State(initialValue: editor.document.bitmap.height)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Image Properties").font(.headline)

            GroupBox("Attributes") {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                    row("File:", fileURL?.lastPathComponent ?? "Not saved yet")
                    row("Last saved:", lastSaved)
                    row("Size on disk:", sizeOnDisk)
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("Size in pixels") {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow {
                        Text("Width:")
                        NumberField(value: clamped($width))
                        Text("px").foregroundStyle(.secondary)
                    }
                    GridRow {
                        Text("Height:")
                        NumberField(value: clamped($height))
                        Text("px").foregroundStyle(.secondary)
                    }
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Shrinking cuts off the right and bottom; growing adds Colour 2 there. New pictures start at this size.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Default") {
                    width = SeuratDocument.defaultPictureSize.width
                    height = SeuratDocument.defaultPictureSize.height
                }
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Button("OK", action: apply)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 320)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).lineLimit(1).truncationMode(.middle)
        }
    }

    private var attributes: [FileAttributeKey: Any]? {
        fileURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path) }
    }

    private var lastSaved: String {
        guard let date = attributes?[.modificationDate] as? Date else { return "Not available" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var sizeOnDisk: String {
        guard let bytes = attributes?[.size] as? Int64 else { return "Not available" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func clamped(_ value: Binding<Int>) -> Binding<Int> {
        Binding { value.wrappedValue } set: { value.wrappedValue = min(max($0, 1), CanvasEditor.maximumSide) }
    }

    private func apply() {
        dismiss()
        SeuratDocument.newPictureSize = (width, height)
        editor.setCanvasSize(PixelSize(width: width, height: height))
    }
}
