// Weak, so Seurat still opens on systems older than Image Playground.
@_weakLinked import ImagePlayground
import SeuratEngine
import SwiftUI

/// The Subject menu's commands.
struct SubjectMenuItems: View {
    let editor: CanvasEditor

    var body: some View {
        Section("The selection's subject, or the picture's") {
            Button("Lift subject") { editor.useSubject(.lift) }
            Button("Remove background") { editor.useSubject(.removeBackground) }
            Button("Copy subject") { editor.useSubject(.copy) }
        }
    }
}

/// Finds the subject of the selection (or the picture) and lifts it out, removes
/// its background or copies it. Shows a spinner while it works.
struct SubjectButton: View {
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        toolbarMenu("Subject: lift it out, remove its background or copy it. Works on the selection, or the whole picture if nothing is selected.") {
            SubjectMenuItems(editor: editor)
        } label: {
            ToolbarMenuLabel {
                if editor.isFindingSubject {
                    ProgressView().controlSize(.small)
                } else {
                    ToolbarSymbol(name: "person.and.background.dotted")
                }
            }
        }
        .disabled(editor.isFindingSubject)
    }
}

/// Reads the words in the selection (or the picture) and shows them to copy.
struct CopyTextButton: View {
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        ToolbarButton(title: "Copy text: read the words in the picture, such as a sign or a document, ready to copy",
                      isEnabled: !editor.isFindingText, action: editor.findText) {
            if editor.isFindingText {
                ProgressView().controlSize(.small)
            } else {
                ToolbarSymbol(name: "text.viewfinder")
            }
        }
    }
}

/// The Smart group: Subject and Erase Object over Copy Text and Create Image, or all of them in one
/// menu when the toolbar is narrow.
struct SmartTools: View {
    @ObservedObject var editor: CanvasEditor
    @ObservedObject var paint: PaintState
    @Environment(\.toolbarLayout) private var layout
    @State private var createsImage = false
    @State private var startingPoint: Image?

    var body: some View {
        Group {
            if layout == .narrow {
                folded
            } else {
                VStack(alignment: .leading, spacing: ToolbarMetrics.gap) {
                    HStack(spacing: ToolbarMetrics.gap) {
                        SubjectButton(editor: editor)
                        ToolbarButton(title: "Erase object: take something out of a photo and fill in behind it",
                                      isSelected: paint.tool == .eraseObject) {
                            paint.select(.eraseObject)
                        } icon: {
                            ToolbarSymbol(name: "eraser.line.dashed")
                        }
                    }
                    HStack(spacing: ToolbarMetrics.gap) {
                        CopyTextButton(editor: editor)
                        IfImagePlayground {
                            ToolbarButton(title: "Create image: describe a picture and Image Playground makes it. The selection, if there is one, is the starting point.",
                                          action: createImage) {
                                ToolbarSymbol(name: "wand.and.sparkles")
                            }
                        }
                    }
                }
            }
        }
        // On the group rather than a button, so the folded menu can open it too.
        .modifier(CreateImageSheet(editor: editor, isPresented: $createsImage, startingPoint: startingPoint))
    }

    private var folded: some View {
        toolbarMenu("Smart: find the subject, erase an object, copy text or create an image") {
            SubjectMenuItems(editor: editor)
                .disabled(editor.isFindingSubject)
            Section {
                Button("Erase object") { paint.select(.eraseObject) }
                Button("Copy text", action: editor.findText).disabled(editor.isFindingText)
                IfImagePlayground {
                    Button("Create image…", action: createImage)
                }
            }
        } label: {
            ToolbarLargeLabel(isSelected: paint.tool == .eraseObject) {
                if editor.isFindingSubject || editor.isFindingText {
                    ProgressView().controlSize(.small)
                } else {
                    ToolbarSymbol(name: "sparkles", size: 18)
                }
            }
        }
    }

    /// Image Playground starts from the selection, if there is one.
    private func createImage() {
        startingPoint = editor.selectionImage.map { Image(decorative: $0.makeCGImage(), scale: 1) }
        createsImage = true
    }
}

/// Shows its content only on Macs and iPads with Image Playground (Apple Intelligence).
private struct IfImagePlayground<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 15.1, iOS 18.1, *) {
            PlaygroundCheck(content: content)
        }
    }
}

@available(macOS 15.1, iOS 18.1, *)
private struct PlaygroundCheck<Content: View>: View {
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    let content: () -> Content

    var body: some View {
        if supportsImagePlayground { content() }
    }
}

/// Image Playground: describe a picture and it's made on the device, then pasted in
/// to move into place.
private struct CreateImageSheet: ViewModifier {
    let editor: CanvasEditor
    @Binding var isPresented: Bool
    let startingPoint: Image?

    func body(content: Content) -> some View {
        if #available(macOS 15.1, iOS 18.1, *) {
            content.imagePlaygroundSheet(isPresented: $isPresented, sourceImage: startingPoint) { url in
                guard let data = try? Data(contentsOf: url), var image = CanvasEditor.decodeImage(data) else { return }
                // Image Playground makes big pictures (2048 pixels square); shrink one
                // to fit inside the picture rather than growing the picture round it.
                let picture = editor.document.bitmap
                let scale = min(1, Double(picture.width) / Double(image.width), Double(picture.height) / Double(image.height))
                if scale < 1 {
                    image = image.resized(width: max(1, Int((Double(image.width) * scale).rounded())),
                                          height: max(1, Int((Double(image.height) * scale).rounded())), smooth: true)
                }
                editor.paste(image, at: PixelPoint(x: (picture.width - image.width) / 2, y: (picture.height - image.height) / 2),
                             actionName: "Create Image")
            }
        } else {
            content
        }
    }
}
