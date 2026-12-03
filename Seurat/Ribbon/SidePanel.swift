import SeuratEngine
import SwiftUI

/// How the window lays out its controls: the Windows 10 Paint ribbon, or the
/// tools down the left with the colours across the top. Chosen in the View menu.
enum AppLayout: String, CaseIterable {
    case sidePanel, ribbon

    static let storageKey = "appLayout"

    #if os(macOS)
    static let standard = AppLayout.sidePanel
    #else
    static let standard = AppLayout.ribbon
    #endif

    var title: String {
        switch self {
        case .sidePanel: "Side Panel"
        case .ribbon: "Classic Ribbon"
        }
    }
}

/// The side-panel layout's top bar: Undo and the picture buttons first, then the
/// colours, then the selection's average and median colours.
struct ColourBar: View {
    @ObservedObject var paint: PaintState
    let editor: CanvasEditor
    let undoManager: UndoManager?
    let picture: SharedPicture
    let actions: PictureActions

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    RibbonGroup(title: "Utilities") {
                        QuickAccessBar(undoManager: undoManager, picture: picture, actions: actions, stacked: true)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .padding(.top, 6)
                    }
                    ColorsGroup(paint: paint)
                    RibbonGroup(title: "Selection colour") {
                        VStack(alignment: .leading, spacing: 2) {
                            SelectionColourButtons(editor: editor)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 6)
                    }
                }
                .frame(height: 96)
                .padding(.horizontal, 4)
            }
            .background(RibbonStyle.background)
            Rectangle().fill(RibbonStyle.separator).frame(height: 1)
        }
    }
}

/// The side-panel layout's tools, down the left of the window in the ribbon's
/// order. The Text tool's options appear at the bottom while it's in use.
struct ToolPanel: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool

    static let width: CGFloat = 140

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { scroller in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    section("Clipboard") {
                        ribbonMenu {
                            PasteMenuItems(editor: editor, importsImage: $importsImage)
                        } label: {
                            RibbonSmallButtonLabel(title: "Paste", showsMenuIndicator: true) { RibbonIcon(kind: .paste) }
                        }
                        CutCopyButtons(editor: editor)
                    }
                    section("Image") {
                        ribbonMenu {
                            SelectMenuItems(paint: paint, editor: editor)
                        } label: {
                            HStack(spacing: 4) {
                                RibbonIcon(kind: .select).frame(width: 20, height: 20)
                                Text("Select").font(.system(size: 12)).fixedSize()
                                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                            }
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .ribbonHighlight(isSelected: paint.tool.isSelection)
                        }
                        ImageButtons(editor: editor, showsResizeDialog: $showsResizeDialog)
                    }
                    section("Smart") {
                        SubjectButton(editor: editor, compact: true)
                        CopyTextButton(editor: editor, compact: true)
                        CreateImageButton(editor: editor, compact: true)
                    }
                    section("Tools") {
                        ToolGrid(paint: paint, editor: editor)
                        BrushesButton(paint: paint, arrowEdge: .trailing, compact: true)
                            .padding(.top, 2)
                    }
                    section("Shapes") {
                        ShapeGallery(paint: paint, columns: 5)
                        ShapeOptionMenus(paint: paint)
                            .padding(.top, 2)
                    }
                    // The Text tool has no sizes of its own, so its options take
                    // Size's place.
                    if paint.tool != .text {
                        section("Size", divider: false) {
                            SizeMenu(paint: paint, compact: true)
                        }
                    } else {
                        section("Text", divider: false) {
                            TextFontControls(paint: paint, fontWidth: Self.width - 16, sideBySide: false)
                            Text("Background")
                                .font(.system(size: 11))
                                .foregroundStyle(RibbonStyle.caption)
                                .padding(.top, 4)
                            TextBackgroundButtons(paint: paint)
                        }
                        .id("text")
                    }
                }
            }
            // Bring the Text options into view on a short window.
            .onChange(of: paint.tool) { _, tool in
                if tool == .text {
                    DispatchQueue.main.async { withAnimation { scroller.scrollTo("text", anchor: .bottom) } }
                }
            }
            }
            .frame(width: Self.width)
            .background(RibbonStyle.background)
            Rectangle().fill(RibbonStyle.separator).frame(width: 1)
        }
    }

    /// A captioned block of the panel, with a line under it.
    private func section<Content: View>(_ title: String, divider: Bool = true,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(RibbonStyle.caption)
                    .padding(.bottom, 3)
                content()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            if divider {
                Rectangle().fill(RibbonStyle.separator).frame(height: 1).padding(.horizontal, 6)
            }
        }
    }
}
