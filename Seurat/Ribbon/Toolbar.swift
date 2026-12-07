import SeuratEngine
import SwiftUI

/// The one toolbar across the top of the window, on the Mac and iPad: icons with
/// tooltips, in captioned groups. The Text group appears while the Text tool is in use.
struct PaintToolbar: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool
    let undoManager: UndoManager?
    let picture: SharedPicture
    let actions: PictureActions
    @Binding var zoom: CGFloat
    let view: ViewOptions

    /// The width of the groups without the Text group, and of the Text group, measured.
    @State private var baseWidth: CGFloat = 0
    @State private var textWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    groups
                        .padding(.horizontal, 6)
                        .measureWidth(into: Binding { baseWidth } set: { width in
                            // Measured only while the Text group is away, so showing it
                            // never waits on a new measurement.
                            if paint.tool != .text { baseWidth = width }
                        })
                        .padding(.leading, leadingInset(in: proxy.size.width))
                        // Hidden until measured, so it doesn't open off to one side.
                        .opacity(baseWidth > 0 ? 1 : 0)
                        .frame(minWidth: proxy.size.width, alignment: .leading)
                }
            }
            .frame(height: ToolbarMetrics.content + 28)
            Rectangle().fill(RibbonStyle.separator).frame(height: 1)
        }
        .background(RibbonStyle.background)
    }

    /// Centred in a wide window, as if the Text group weren't there: it opens to the
    /// right, so choosing the Text tool doesn't slide the buttons under the pointer.
    /// Moves left only as far as it must to fit, and scrolls in a narrow window.
    private func leadingInset(in available: CGFloat) -> CGFloat {
        let width = baseWidth + (paint.tool == .text ? textWidth : 0)
        return max(0, min((available - baseWidth) / 2, available - width))
    }

    private var groups: some View {
        HStack(alignment: .top, spacing: 0) {
            // First, so Undo stays in view in a narrow window or iPad portrait. Kept out
            // of the Mac's title bar: a window toolbar there hid the window buttons in
            // full screen.
            ToolbarGroup(title: "Picture") {
                PictureButtons(undoManager: undoManager, document: editor.document, picture: picture, actions: actions, paint: paint,
                               zoom: $zoom, view: view)
            }
            ToolbarGroup(title: "Selection") { SelectButton(paint: paint, editor: editor, importsImage: $importsImage) }
            ToolbarGroup(title: "Image") { ImageButtons(editor: editor, showsResizeDialog: $showsResizeDialog) }
            ToolbarGroup(title: "Tools") { ToolGrid(paint: paint, editor: editor) }
            if paint.tool == .text {
                ToolbarGroup(title: "Text") { TextOptions(paint: paint) }
                    .measureWidth(into: $textWidth)
            }
            ToolbarGroup(title: "Brushes") { BrushesButton(paint: paint) }
            ToolbarGroup(title: "Shapes") {
                HStack(spacing: 8) {
                    ShapeGallery(paint: paint)
                    ShapeOptionMenus(paint: paint)
                }
            }
            ToolbarGroup(title: "Size") { SizeMenu(paint: paint) }
            ToolbarGroup(title: "Colours") { ColorsGroup(paint: paint) }
            ToolbarGroup(title: "Smart", divider: false) {
                HStack(spacing: ToolbarMetrics.gap) {
                    SubjectButton(editor: editor)
                    CopyTextButton(editor: editor)
                    CreateImageButton(editor: editor)
                }
            }
        }
    }
}

extension View {
    /// Keeps a binding up to date with this view's width.
    func measureWidth(into width: Binding<CGFloat>) -> some View {
        background(GeometryReader { proxy in
            Color.clear
                .onAppear { width.wrappedValue = proxy.size.width }
                .onChange(of: proxy.size.width) { _, newWidth in width.wrappedValue = newWidth }
        })
    }
}

// MARK: - Selection

/// Click for the selection tool; the arrow underneath opens the selection menu.
struct SelectButton: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var importsImage: Bool

    var body: some View {
        VStack(spacing: 0) {
            Button { paint.select(paint.tool == .freeFormSelect ? .freeFormSelect : .select) } label: {
                RibbonIcon(kind: .select)
                    .frame(width: 26, height: 26)
                    .frame(width: 42, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Select")
            .accessibilityLabel("Select")
            toolbarMenu("Selection shapes, options and clipboard") {
                SelectMenuItems(paint: paint, editor: editor, importsImage: $importsImage)
            } label: {
                MenuChevron()
                    .frame(width: 42, height: 18)
                    .contentShape(Rectangle())
            }
        }
        .ribbonHighlight(isSelected: paint.tool.isSelection)
    }
}

/// Select's menu: the selection shapes and options, the clipboard, and the
/// selection's own colours.
struct SelectMenuItems: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var importsImage: Bool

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
        Section("Clipboard") {
            Button("Cut", action: editor.cut).disabled(!editor.hasSelection)
            Button("Copy", action: editor.copy).disabled(!editor.hasSelection)
            Button("Paste") { editor.pasteFromClipboard() }
            Button("Paste from…") { importsImage = true }
        }
        Section("Colour from the selection") {
            Menu("Average colour") {
                Button("As Colour 1") { editor.useSelectionColour(.average, for: .primary) }
                Button("As Colour 2") { editor.useSelectionColour(.average, for: .secondary) }
            }
            Menu("Median colour") {
                Button("As Colour 1") { editor.useSelectionColour(.median, for: .primary) }
                Button("As Colour 2") { editor.useSelectionColour(.median, for: .secondary) }
            }
            Menu("Most common colour") {
                Button("As Colour 1") { editor.useSelectionColour(.mostCommon, for: .primary) }
                Button("As Colour 2") { editor.useSelectionColour(.mostCommon, for: .secondary) }
            }
        }
        .disabled(!editor.hasSelection)
    }
}

// MARK: - Image

/// Crop and Resize over the Rotate and Flip menus.
struct ImageButtons: View {
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @State private var showsRotateDialog = false

    var body: some View {
        Grid(horizontalSpacing: ToolbarMetrics.gap, verticalSpacing: ToolbarMetrics.gap) {
            GridRow {
                ToolbarButton(title: "Crop to the selection", isEnabled: editor.hasSelection, action: editor.crop) {
                    RibbonIcon(kind: .crop)
                }
                ToolbarButton(title: "Resize and skew", action: { showsResizeDialog = true }) {
                    RibbonIcon(kind: .resize)
                }
            }
            GridRow {
                toolbarMenu("Rotate") {
                    Button("Rotate right 90°") { editor.transform("Rotate") { $0.rotated(.right) } }
                    Button("Rotate left 90°") { editor.transform("Rotate") { $0.rotated(.left) } }
                    Button("Rotate 180°") { editor.transform("Rotate") { $0.rotated(.halfTurn) } }
                    Divider()
                    Button("Rotate by angle…") { showsRotateDialog = true }
                } label: {
                    ToolbarMenuLabel { RibbonIcon(kind: .rotate) }
                }
                toolbarMenu("Flip") {
                    Button("Flip vertical") { editor.transform("Flip") { $0.flipped(horizontally: false) } }
                    Button("Flip horizontal") { editor.transform("Flip") { $0.flipped(horizontally: true) } }
                } label: {
                    ToolbarMenuLabel { ToolbarSymbol(name: "arrow.left.and.right.righttriangle.left.righttriangle.right", size: 14) }
                }
            }
        }
        .sheet(isPresented: $showsRotateDialog) {
            RotateDialog(editor: editor) { showsRotateDialog = false }
        }
    }
}

// MARK: - Tools

/// Pencil, Fill, Text and Eraser over the Colour picker, Magnifier and Hand.
struct ToolGrid: View {
    @ObservedObject var paint: PaintState
    let editor: CanvasEditor

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: ToolbarMetrics.gap, verticalSpacing: ToolbarMetrics.gap) {
            GridRow {
                toolButton(.pencil, icon: .pencil)
                toolButton(.fill, icon: .fill)
                toolButton(.text, icon: .text)
                toolButton(.eraser, icon: .eraser)
            }
            GridRow {
                #if os(macOS)
                ToolbarButton(title: "Colour picker: pick a colour from the picture, or from anywhere on screen with the magnifier",
                              isSelected: paint.tool == .pickColor, action: editor.pickColourWithMagnifier) {
                    RibbonIcon(kind: .colorPicker)
                }
                #else
                toolButton(.pickColor, icon: .colorPicker)
                #endif
                toolButton(.magnifier, icon: .magnifier)
                ToolbarButton(title: "Hand (or hold Space)", isSelected: paint.tool == .hand) {
                    paint.select(.hand)
                } icon: {
                    ToolbarSymbol(name: "hand.raised")
                }
            }
        }
    }

    private func toolButton(_ tool: Tool, icon: RibbonIcon.Kind) -> some View {
        ToolbarButton(title: tool.name, isSelected: paint.tool == tool) {
            paint.select(tool)
        } icon: {
            RibbonIcon(kind: icon)
        }
    }
}

// MARK: - Text

/// The Text tool's font, size and style, and whether its box is filled with Colour 2.
struct TextOptions: View {
    @ObservedObject var paint: PaintState

    private static let families: [String] = {
        #if os(macOS)
        NSFontManager.shared.availableFontFamilies
        #else
        UIFont.familyNames.sorted()
        #endif
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: ToolbarMetrics.gap) {
            HStack(spacing: 6) {
                Picker("Font", selection: $paint.settings.textStyle.fontFamily) {
                    ForEach(Self.families, id: \.self) { Text($0).tag($0) }
                }
                .frame(width: 150)
                Picker("Size", selection: $paint.settings.textStyle.size) {
                    ForEach(TextStyle.sizes, id: \.self) { Text("\(Int($0))").tag($0) }
                }
                .frame(width: 64)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            HStack(spacing: ToolbarMetrics.gap) {
                styleToggle("Bold", systemImage: "bold", isOn: $paint.settings.textStyle.bold)
                styleToggle("Italic", systemImage: "italic", isOn: $paint.settings.textStyle.italic)
                styleToggle("Underline", systemImage: "underline", isOn: $paint.settings.textStyle.underline)
                styleToggle("Strikethrough", systemImage: "strikethrough", isOn: $paint.settings.textStyle.strikethrough)
                Rectangle().fill(RibbonStyle.separator).frame(width: 1, height: 16).padding(.horizontal, 4)
                ToolbarButton(title: "Opaque: fill the text box with Colour 2", systemImage: "square.fill",
                              isSelected: paint.settings.textOpaque) { paint.settings.textOpaque = true }
                ToolbarButton(title: "Transparent: no box behind the text", systemImage: "square.dashed",
                              isSelected: !paint.settings.textOpaque) { paint.settings.textOpaque = false }
            }
        }
    }

    private func styleToggle(_ title: String, systemImage: String, isOn: Binding<Bool>) -> some View {
        ToolbarButton(title: title, systemImage: systemImage, isSelected: isOn.wrappedValue) {
            isOn.wrappedValue.toggle()
        }
    }
}

// MARK: - Brushes

/// Click to paint with the current brush; the arrow opens the gallery of brush types.
struct BrushesButton: View {
    @ObservedObject var paint: PaintState
    @State private var showsBrushes = false

    var body: some View {
        VStack(spacing: 0) {
            Button { paint.select(.brush) } label: {
                RibbonIcon(kind: .brushes)
                    .frame(width: 26, height: 26)
                    .frame(width: 42, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Brush: \(paint.settings.brushKind.name)")
            .accessibilityLabel("Brush")
            Button { showsBrushes = true } label: {
                MenuChevron()
                    .frame(width: 42, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Brush types")
            .accessibilityLabel("Brush types")
        }
        .ribbonHighlight(isSelected: paint.tool == .brush)
        .popover(isPresented: $showsBrushes, arrowEdge: .bottom) {
            BrushGallery(paint: paint) { showsBrushes = false }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(RibbonStyle.background)
        }
    }
}

// MARK: - Shapes

/// Every shape, in two rows of eight on a white field.
struct ShapeGallery: View {
    @ObservedObject var paint: PaintState
    private static let columns = 8

    var body: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<(Tool.shapes.count + Self.columns - 1) / Self.columns, id: \.self) { row in
                GridRow {
                    ForEach(Array(Tool.shapes.dropFirst(row * Self.columns).prefix(Self.columns)), id: \.self) { tool in
                        Button { paint.select(tool) } label: {
                            ShapeIcon(tool: tool)
                                .frame(width: 24, height: 24)
                                .ribbonHighlight(isSelected: paint.tool == tool)
                        }
                        .buttonStyle(.plain)
                        .help(tool.name)
                        .accessibilityLabel(tool.name)
                    }
                }
            }
        }
        .padding(3)
        .background(RibbonStyle.tabBackground, in: RoundedRectangle(cornerRadius: ToolbarMetrics.cornerRadius + 1))
        .overlay(RoundedRectangle(cornerRadius: ToolbarMetrics.cornerRadius + 1).strokeBorder(RibbonStyle.separator))
    }
}

/// The Outline and Fill menus for closed shapes.
struct ShapeOptionMenus: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        VStack(spacing: ToolbarMetrics.gap) {
            optionMenu(title: "Outline", icon: .outline, isOn: $paint.settings.shapeOutline, offLabel: "No outline")
            optionMenu(title: "Fill", icon: .shapeFill, isOn: $paint.settings.shapeFill, offLabel: "No fill")
        }
    }

    private func optionMenu(title: String, icon: RibbonIcon.Kind, isOn: Binding<Bool>, offLabel: String) -> some View {
        let isEnabled = paint.tool.isClosedShape
        return toolbarMenu("Shape \(title.lowercased())") {
            Picker(title, selection: isOn) {
                Text(offLabel).tag(false)
                Text("Solid colour").tag(true)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            ToolbarMenuLabel(isEnabled: isEnabled) { RibbonIcon(kind: icon) }
        }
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
            .foregroundStyle(Color.primary.opacity(0.8))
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

// MARK: - Size

/// A menu of the current tool's sizes.
struct SizeMenu: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        let sizes = ToolSettings.sizes(for: paint.tool)
        toolbarMenu(paint.settings.size(for: paint.tool).map { "Size: \($0) px" } ?? "Size") {
            Picker("Size", selection: sizeBinding) {
                ForEach(sizes, id: \.self) { size in
                    Text("\(size) px").tag(size)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            ToolbarLargeLabel(isEnabled: !sizes.isEmpty) {
                VStack(spacing: 3) {
                    ForEach([1.0, 2, 3, 5], id: \.self) { height in
                        Capsule().frame(width: 24, height: height)
                    }
                }
                .foregroundStyle(.primary)
            }
        }
        .disabled(sizes.isEmpty)
    }

    private var sizeBinding: Binding<Int> {
        Binding {
            paint.settings.size(for: paint.tool) ?? 1
        } set: { size in
            paint.settings.setSize(size, for: paint.tool)
        }
    }
}
