import SeuratEngine
import SwiftUI

struct HomeTab: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool

    var body: some View {
        HStack(spacing: 0) {
            clipboard
            image
            RibbonGroup(title: "Smart") {
                HStack(alignment: .top, spacing: 2) {
                    SubjectButton(editor: editor)
                    CopyTextButton(editor: editor)
                    CreateImageButton(editor: editor)
                }
            }
            RibbonGroup(title: "Tools") { ToolGrid(paint: paint, editor: editor) }
            RibbonGroup(title: "") { BrushesButton(paint: paint, arrowEdge: .top) }
            RibbonGroup(title: "Shapes") {
                HStack(alignment: .top, spacing: 6) {
                    ShapeGallery(paint: paint, columns: 7)
                        .frame(width: 172, height: 70, alignment: .topLeading)
                    ShapeOptionMenus(paint: paint)
                }
            }
            RibbonGroup(title: "") { SizeMenu(paint: paint) }
            ColorsGroup(paint: paint)
        }
    }

    private var clipboard: some View {
        RibbonGroup(title: "Clipboard") {
            HStack(alignment: .top, spacing: 2) {
                ribbonMenu {
                    PasteMenuItems(editor: editor, importsImage: $importsImage)
                } label: {
                    RibbonLargeButton(title: "Paste", showsMenuIndicator: true, action: {}) { RibbonIcon(kind: .paste) }.label
                }
                VStack(alignment: .leading, spacing: 2) {
                    CutCopyButtons(editor: editor)
                }
            }
        }
    }

    private var image: some View {
        RibbonGroup(title: "Image") {
            HStack(alignment: .top, spacing: 2) {
                ribbonMenu {
                    SelectMenuItems(paint: paint, editor: editor)
                } label: {
                    RibbonLargeButton(title: "Select", isSelected: paint.tool.isSelection, showsMenuIndicator: true, action: {}) {
                        RibbonIcon(kind: .select)
                    }
                    .label
                }
                VStack(alignment: .leading, spacing: 2) {
                    ImageButtons(editor: editor, showsResizeDialog: $showsResizeDialog)
                }
                VStack(alignment: .leading, spacing: 2) {
                    SelectionColourButtons(editor: editor)
                }
            }
        }
    }
}

/// A ribbon button that opens a menu.
func ribbonMenu<Items: View, Label: View>(@ViewBuilder items: () -> Items, @ViewBuilder label: () -> Label) -> some View {
    Menu(content: items, label: label)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
}

// MARK: - Pieces shared by the ribbon and the side panel

/// Paste's menu: from the clipboard, or from an image file.
struct PasteMenuItems: View {
    let editor: CanvasEditor
    @Binding var importsImage: Bool

    var body: some View {
        Button("Paste") { editor.pasteFromClipboard() }
        Button("Paste from…") { importsImage = true }
    }
}

/// Cut and Copy, for the selection.
struct CutCopyButtons: View {
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        RibbonSmallButton(title: "Cut", isEnabled: editor.hasSelection, action: editor.cut) { RibbonIcon(kind: .cut) }
        RibbonSmallButton(title: "Copy", isEnabled: editor.hasSelection, action: editor.copy) { RibbonIcon(kind: .copy) }
    }
}

/// Select's menu: the selection shapes and options.
struct SelectMenuItems: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        Section("Selection shapes") {
            Button("Rectangular selection") { paint.select(.select) }
            Button("Free-form selection") { paint.select(.freeFormSelect) }
        }
        Section("Selection options") {
            Button("Select all") { editor.selectAll() }
            Button("Delete") { editor.deleteLive() }
                .disabled(!editor.hasSelection)
            Toggle("Transparent selection", isOn: $paint.settings.transparentSelection)
        }
    }
}

/// Crop, Resize and the Rotate menu.
struct ImageButtons: View {
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @State private var showsRotateDialog = false

    var body: some View {
        RibbonSmallButton(title: "Crop", isEnabled: editor.hasSelection, action: editor.crop) { RibbonIcon(kind: .crop) }
        RibbonSmallButton(title: "Resize", action: { showsResizeDialog = true }) { RibbonIcon(kind: .resize) }
        ribbonMenu {
            Button("Rotate right 90°") { editor.transform("Rotate") { $0.rotated(.right) } }
            Button("Rotate left 90°") { editor.transform("Rotate") { $0.rotated(.left) } }
            Button("Rotate 180°") { editor.transform("Rotate") { $0.rotated(.halfTurn) } }
            Button("Rotate by angle…") { showsRotateDialog = true }
            Divider()
            Button("Flip vertical") { editor.transform("Flip") { $0.flipped(horizontally: false) } }
            Button("Flip horizontal") { editor.transform("Flip") { $0.flipped(horizontally: true) } }
        } label: {
            RibbonSmallButtonLabel(title: "Rotate", showsMenuIndicator: true) { RibbonIcon(kind: .rotate) }
        }
        .sheet(isPresented: $showsRotateDialog) {
            RotateDialog(editor: editor) { showsRotateDialog = false }
        }
    }
}

/// Average colour and Median colour of the selection.
struct SelectionColourButtons: View {
    @ObservedObject var editor: CanvasEditor

    var body: some View {
        // Click for the average as Colour 1; right-click for Colour 2 or
        // the most common colour instead.
        RibbonSmallButton(title: "Average colour", isEnabled: editor.hasSelection,
                          action: { editor.useSelectionColour(.average, for: .primary) }) {
            Image(systemName: "eyedropper.halffull").font(.system(size: 14))
        }
        .help("Set Colour 1 to the selection's average colour. Right-click for more.")
        .contextMenu {
            Button("Average colour as Colour 1") { editor.useSelectionColour(.average, for: .primary) }
            Button("Average colour as Colour 2") { editor.useSelectionColour(.average, for: .secondary) }
            Divider()
            Button("Most common colour as Colour 1") { editor.useSelectionColour(.mostCommon, for: .primary) }
            Button("Most common colour as Colour 2") { editor.useSelectionColour(.mostCommon, for: .secondary) }
        }
        .disabled(!editor.hasSelection)
        RibbonSmallButton(title: "Median colour", isEnabled: editor.hasSelection,
                          action: { editor.useSelectionColour(.median, for: .primary) }) {
            Image(systemName: "eyedropper").font(.system(size: 14))
        }
        .help("Set Colour 1 to the selection's median colour, which small specks of other colours don't sway. Right-click for Colour 2.")
        .contextMenu {
            Button("Median colour as Colour 1") { editor.useSelectionColour(.median, for: .primary) }
            Button("Median colour as Colour 2") { editor.useSelectionColour(.median, for: .secondary) }
        }
        .disabled(!editor.hasSelection)
    }
}

/// Pencil, Fill and Text over Eraser, Colour picker, Magnifier and the Hand.
struct ToolGrid: View {
    @ObservedObject var paint: PaintState
    let editor: CanvasEditor

    var body: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 4) {
            GridRow {
                toolButton(.pencil, icon: .pencil)
                toolButton(.fill, icon: .fill)
                toolButton(.text, icon: .text)
            }
            GridRow {
                toolButton(.eraser, icon: .eraser)
                #if os(macOS)
                RibbonSmallButton(title: "Colour picker", showsTitle: false, isSelected: paint.tool == .pickColor,
                                  action: pickColour) {
                    RibbonIcon(kind: .colorPicker)
                }
                .help("Colour picker: click the picture for Colour 1, right-click for Colour 2. To pick from another app, move the pointer out of the window, or click this button again.")
                #else
                toolButton(.pickColor, icon: .colorPicker)
                #endif
                toolButton(.magnifier, icon: .magnifier)
                RibbonSmallButton(title: "Hand (or hold Space)", showsTitle: false, isSelected: paint.tool == .hand) {
                    paint.select(.hand)
                } icon: {
                    Image(systemName: "hand.raised")
                        .font(.system(size: 15))
                        .foregroundStyle(Color(red: 0.55, green: 0.36, blue: 0.2))
                }
            }
        }
    }

    #if os(macOS)
    /// Picks the Colour picker; clicked again, opens the macOS magnifier for
    /// picking from anywhere on screen.
    private func pickColour() {
        if paint.tool == .pickColor {
            editor.pickColourWithMagnifier()
        } else {
            paint.select(.pickColor)
        }
    }
    #endif

    private func toolButton(_ tool: Tool, icon: RibbonIcon.Kind) -> some View {
        RibbonSmallButton(title: tool.name, showsTitle: false, isSelected: paint.tool == tool) {
            paint.select(tool)
        } icon: {
            RibbonIcon(kind: icon)
        }
    }
}

/// Click to paint with the current brush; the gallery picks a different brush type.
struct BrushesButton: View {
    @ObservedObject var paint: PaintState
    let arrowEdge: Edge
    /// A one-line button, for the side panel.
    var compact = false
    @State private var showsBrushes = false

    var body: some View {
        Group {
            if compact {
                Button { showsBrushes = true } label: {
                    HStack(spacing: 4) {
                        RibbonIcon(kind: .brushes).frame(width: 22, height: 22)
                        Text("Brushes").font(.system(size: 12)).fixedSize()
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .ribbonHighlight(isSelected: paint.tool == .brush)
                }
                .buttonStyle(.plain)
                .help("Brushes")
            } else {
                RibbonLargeButton(title: "Brushes", isSelected: paint.tool == .brush, showsMenuIndicator: true) {
                    showsBrushes = true
                } icon: {
                    RibbonIcon(kind: .brushes)
                }
            }
        }
        .popover(isPresented: $showsBrushes, arrowEdge: arrowEdge) {
            BrushGallery(paint: paint) { showsBrushes = false }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(RibbonStyle.background)
        }
    }
}

/// The shape gallery in a white box.
struct ShapeGallery: View {
    @ObservedObject var paint: PaintState
    let columns: Int

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 2), count: columns), spacing: 2) {
            ForEach(Tool.shapes, id: \.self) { tool in
                Button { paint.select(tool) } label: {
                    ShapeIcon(tool: tool)
                        .frame(width: 22, height: 22)
                        .ribbonHighlight(isSelected: paint.tool == tool)
                }
                .buttonStyle(.plain)
                .help(tool.name)
                .accessibilityLabel(tool.name)
            }
        }
        .padding(3)
        .background(RibbonStyle.tabBackground)
        .overlay(Rectangle().strokeBorder(RibbonStyle.separator))
    }
}

/// The Outline and Fill menus for closed shapes.
struct ShapeOptionMenus: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            optionMenu(title: "Outline", icon: .outline, isOn: $paint.settings.shapeOutline,
                       offLabel: "No outline", isEnabled: paint.tool.isClosedShape)
            optionMenu(title: "Fill", icon: .shapeFill, isOn: $paint.settings.shapeFill,
                       offLabel: "No fill", isEnabled: paint.tool.isClosedShape)
        }
    }

    private func optionMenu(title: String, icon: RibbonIcon.Kind, isOn: Binding<Bool>, offLabel: String, isEnabled: Bool) -> some View {
        Menu {
            Picker(title, selection: isOn) {
                Text(offLabel).tag(false)
                Text("Solid colour").tag(true)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 4) {
                RibbonIcon(kind: icon).frame(width: 20, height: 20)
                Text(title).font(.system(size: 12))
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .ribbonHighlight(isEnabled: isEnabled)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(!isEnabled)
    }
}

/// Small line-art previews for the shape gallery. Box shapes use the engine's own
/// outlines, so each icon matches what gets drawn.
struct ShapeIcon: View {
    let tool: Tool

    var body: some View {
        path
            .stroke(style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            .foregroundStyle(Color.accentColor)
            .frame(width: 22, height: 22)
    }

    private var path: Path {
        switch tool {
        case .line:
            return Path { p in
                p.move(to: CGPoint(x: 4, y: 4))
                p.addLine(to: CGPoint(x: 18, y: 18))
            }
        case .curve:
            return Path { p in
                p.move(to: CGPoint(x: 3, y: 17))
                p.addCurve(to: CGPoint(x: 19, y: 5), control1: CGPoint(x: 6, y: 1), control2: CGPoint(x: 15, y: 22))
            }
        case .polygon:
            return Path { p in
                p.addLines([CGPoint(x: 4, y: 17), CGPoint(x: 6, y: 6), CGPoint(x: 13, y: 4), CGPoint(x: 18, y: 10),
                            CGPoint(x: 12, y: 12), CGPoint(x: 15, y: 18)])
                p.closeSubpath()
            }
        default:
            guard let kind = tool.shapeKind else { return Path() }
            let wide: Set<ShapeKind> = [.ellipse, .rectangle, .roundedRectangle, .leftArrow, .rightArrow]
            let box = wide.contains(kind) ? CGRect(x: 3, y: 5.5, width: 16, height: 11) : CGRect(x: 4, y: 3.5, width: 14, height: 15)
            return kind.path(in: box).map { Path($0) } ?? Path()
        }
    }
}

/// The Size button: a menu of the current tool's sizes.
struct SizeMenu: View {
    @ObservedObject var paint: PaintState
    /// A one-line button, for the side panel.
    var compact = false

    var body: some View {
        let sizes = ToolSettings.sizes(for: paint.tool)
        Menu {
            Picker("Size", selection: sizeBinding) {
                ForEach(sizes, id: \.self) { size in
                    Text("\(size) px").tag(size)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            if compact {
                HStack(spacing: 6) {
                    lines(width: 22, spacing: 2).frame(width: 22, height: 20)
                    Text(paint.settings.size(for: paint.tool).map { "\($0) px" } ?? "Size")
                        .font(.system(size: 12)).fixedSize()
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 1)
                .ribbonHighlight(isEnabled: !sizes.isEmpty)
            } else {
                RibbonLargeButton(title: "Size", isEnabled: !sizes.isEmpty, showsMenuIndicator: true, action: {}) {
                    lines(width: 28, spacing: 3)
                }
                .label
            }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(sizes.isEmpty)
    }

    private func lines(width: CGFloat, spacing: CGFloat) -> some View {
        VStack(spacing: spacing) {
            ForEach([1.0, 2, 3, 5], id: \.self) { height in
                Rectangle().frame(width: width, height: height)
            }
        }
    }

    private var sizeBinding: Binding<Int> {
        Binding {
            paint.settings.size(for: paint.tool) ?? 1
        } set: { size in
            paint.settings.setSize(size, for: paint.tool)
        }
    }
}
