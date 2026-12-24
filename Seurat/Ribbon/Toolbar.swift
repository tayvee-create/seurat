import SeuratEngine
import SwiftUI

/// The one toolbar across the top of the window, on the Mac and iPad: icons with
/// tooltips, in captioned groups. The Text or Steps group appears while that tool is
/// in use.
///
/// It fits itself to the window: the roomiest layout that fits is shown, the
/// palette folds into a button when space runs short, then the groups close up and
/// the colour codes go, then the Image and Smart groups fold into menus, and only a
/// window too narrow even for that scrolls sideways.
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

    /// The width of the groups as shown, and of the Text or Steps group among them,
    /// measured.
    @State private var rowWidth: CGFloat = 0
    @State private var optionsWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                // The first that fits the width is shown.
                ViewThatFits(in: .horizontal) {
                    row(.regular, in: proxy.size.width)
                    row(.compact, in: proxy.size.width)
                    row(.tight, in: proxy.size.width)
                    row(.narrow, in: proxy.size.width)
                    ScrollView(.horizontal, showsIndicators: false) {
                        groups(.narrow)
                            .padding(.horizontal, 6)
                            .measureWidth(into: $rowWidth)
                    }
                }
                .frame(width: proxy.size.width, alignment: .leading)
            }
            .frame(height: ToolbarMetrics.content + 28)
            Rectangle().fill(RibbonStyle.separator).frame(height: 1)
        }
        .background(RibbonStyle.background)
    }

    /// One layout at its natural width, centred in the space. The centring is an
    /// offset, which doesn't change the width ViewThatFits sees.
    private func row(_ layout: ToolbarLayout, in available: CGFloat) -> some View {
        groups(layout)
            .padding(.horizontal, 6)
            .fixedSize()
            .measureWidth(into: $rowWidth)
            .offset(x: leadingInset(in: available))
            // Hidden until measured, so it doesn't open off to one side.
            .opacity(rowWidth > 0 ? 1 : 0)
    }

    /// Centred in a wide window, as if the Text or Steps group weren't there: it
    /// opens to the right, so choosing the tool doesn't slide the buttons under the pointer.
    /// Moves left only as far as it must to fit.
    private func leadingInset(in available: CGFloat) -> CGFloat {
        let base = rowWidth - (paint.tool == .text || paint.tool == .step ? optionsWidth : 0)
        return max(0, min((available - base) / 2, available - rowWidth))
    }

    private func groups(_ layout: ToolbarLayout) -> some View {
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
                    .measureWidth(into: $optionsWidth)
            }
            if paint.tool == .step {
                ToolbarGroup(title: "Steps") { StepOptions(paint: paint) }
                    .measureWidth(into: $optionsWidth)
            }
            ToolbarGroup(title: "Brushes") { BrushesButton(paint: paint) }
            ToolbarGroup(title: "Shapes") {
                HStack(spacing: 8) {
                    RecentShapes(paint: paint)
                    ShapeOptionMenus(paint: paint)
                }
            }
            ToolbarGroup(title: "Size") { SizeMenu(paint: paint) }
            ToolbarGroup(title: "Colours") { ColorsGroup(paint: paint) }
            ToolbarGroup(title: "Smart", divider: false) { SmartTools(editor: editor) }
        }
        .environment(\.toolbarLayout, layout)
    }
}

/// How much the toolbar spreads out, from everything in view to as narrow as it goes.
enum ToolbarLayout: Comparable {
    /// Everything in view.
    case regular
    /// The palette and custom colours folded into a button.
    case compact
    /// Also closer-set groups, and Colour 1 and 2 without their hex codes (which
    /// stay in their tooltips and the status bar).
    case tight
    /// Also the Image and Smart groups each folded into one menu button: they're
    /// used now and then, so the extra click costs little. Undo, Redo and the
    /// tools, used all the time, always stay one click away.
    case narrow
}

extension EnvironmentValues {
    @Entry var toolbarLayout = ToolbarLayout.regular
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

/// Crop, Resize and Hide over the Rotate and Flip menus, or all of them in one menu
/// when the toolbar is narrow.
struct ImageButtons: View {
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @State private var showsRotateDialog = false
    @Environment(\.toolbarLayout) private var layout

    var body: some View {
        Group {
            if layout == .narrow {
                folded
            } else {
                grid
            }
        }
        .sheet(isPresented: $showsRotateDialog) {
            RotateDialog(editor: editor) { showsRotateDialog = false }
        }
    }

    private var folded: some View {
        toolbarMenu("Image: crop, resize, rotate, flip and hide") {
            Button("Crop to the selection", action: editor.crop).disabled(!editor.hasSelection)
            Button("Resize and skew…") { showsResizeDialog = true }
            Menu("Rotate") { rotateItems }
            Menu("Flip") { flipItems }
            Menu("Hide the selection") { hideItems }.disabled(!editor.hasSelection)
        } label: {
            ToolbarLargeLabel { RibbonIcon(kind: .resize) }
        }
    }

    @ViewBuilder private var rotateItems: some View {
        Button("Rotate right 90°") { editor.transform("Rotate") { $0.rotated(.right) } }
        Button("Rotate left 90°") { editor.transform("Rotate") { $0.rotated(.left) } }
        Button("Rotate 180°") { editor.transform("Rotate") { $0.rotated(.halfTurn) } }
        Divider()
        Button("Rotate by angle…") { showsRotateDialog = true }
    }

    @ViewBuilder private var flipItems: some View {
        Button("Flip vertical") { editor.transform("Flip") { $0.flipped(horizontally: false) } }
        Button("Flip horizontal") { editor.transform("Flip") { $0.flipped(horizontally: true) } }
    }

    @ViewBuilder private var hideItems: some View {
        Button("Blur") { editor.hideSelection(.blur) }
        Button("Pixelate") { editor.hideSelection(.pixelate) }
        Button("Black out (safest)") { editor.hideSelection(.blackOut) }
    }

    private var grid: some View {
        Grid(horizontalSpacing: ToolbarMetrics.gap, verticalSpacing: ToolbarMetrics.gap) {
            GridRow {
                ToolbarButton(title: "Crop to the selection", isEnabled: editor.hasSelection, action: editor.crop) {
                    RibbonIcon(kind: .crop)
                }
                ToolbarButton(title: "Resize and skew", action: { showsResizeDialog = true }) {
                    RibbonIcon(kind: .resize)
                }
                toolbarMenu("Hide the selection, such as a name or a face. Blurred or pixelated text can sometimes be worked out, so black out anything private.") {
                    hideItems
                } label: {
                    ToolbarMenuLabel(isEnabled: editor.hasSelection) { ToolbarSymbol(name: "eye.slash", size: 14) }
                }
                .disabled(!editor.hasSelection)
            }
            GridRow {
                toolbarMenu("Rotate") {
                    rotateItems
                } label: {
                    ToolbarMenuLabel { RibbonIcon(kind: .rotate) }
                }
                toolbarMenu("Flip") {
                    flipItems
                } label: {
                    ToolbarMenuLabel { ToolbarSymbol(name: "arrow.left.and.right.righttriangle.left.righttriangle.right", size: 14) }
                }
            }
        }
    }
}

// MARK: - Tools

/// Pencil, Fill, Text and Eraser over the Colour picker, Magnifier, Hand and
/// Numbered steps.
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
                ToolbarButton(title: "Numbered steps: each click stamps the next number", isSelected: paint.tool == .step) {
                    paint.select(.step)
                } icon: {
                    RibbonIcon(kind: .step)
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

// MARK: - Steps

/// The number the next badge gets, and a way back to 1.
struct StepOptions: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        VStack(alignment: .leading, spacing: ToolbarMetrics.gap) {
            Stepper(value: $paint.settings.stepNumber, in: ToolSettings.stepNumbers) {
                Text("Next: \(paint.settings.stepNumber)")
                    .monospacedDigit()
                    // Room for three figures, so counting on doesn't move the toolbar.
                    .frame(minWidth: 62, alignment: .leading)
            }
            Button("Start again at 1") { paint.settings.stepNumber = 1 }
                .disabled(paint.settings.stepNumber == 1)
        }
        .font(.system(size: 12))
        .controlSize(.small)
        .fixedSize()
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

/// The four shapes used most recently, on a white field, with an arrow beside them
/// that opens every shape.
struct RecentShapes: View {
    @ObservedObject var paint: PaintState
    @State private var showsAll = false

    var body: some View {
        HStack(spacing: 2) {
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(Array(paint.recentShapes.dropFirst(row * 2).prefix(2)), id: \.self) { tool in
                            ShapeButton(tool: tool, paint: paint)
                        }
                    }
                }
            }
            Button { showsAll = true } label: {
                MenuChevron()
                    .frame(width: 14, height: 50)
                    .ribbonHighlight()
            }
            .buttonStyle(.plain)
            .help("All shapes")
            .accessibilityLabel("All shapes")
        }
        .shapeField()
        .popover(isPresented: $showsAll, arrowEdge: .bottom) {
            ShapeGallery(paint: paint) { showsAll = false }
                .padding(8)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(RibbonStyle.background)
        }
    }
}

/// Every shape, in rows of eight on a white field. Picking one puts it among
/// the toolbar's recent shapes.
struct ShapeGallery: View {
    @ObservedObject var paint: PaintState
    var onPick: () -> Void = {}
    private static let columns = 8

    var body: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<(Tool.shapes.count + Self.columns - 1) / Self.columns, id: \.self) { row in
                GridRow {
                    ForEach(Array(Tool.shapes.dropFirst(row * Self.columns).prefix(Self.columns)), id: \.self) { tool in
                        ShapeButton(tool: tool, paint: paint, onPick: onPick)
                    }
                }
            }
        }
        .shapeField()
    }
}

/// One shape's button, highlighted while it's the tool in use.
private struct ShapeButton: View {
    let tool: Tool
    @ObservedObject var paint: PaintState
    var onPick: () -> Void = {}

    var body: some View {
        Button {
            paint.select(tool)
            onPick()
        } label: {
            ShapeIcon(tool: tool)
                .frame(width: 24, height: 24)
                .ribbonHighlight(isSelected: paint.tool == tool)
        }
        .buttonStyle(.plain)
        .help(tool.name)
        .accessibilityLabel(tool.name)
    }
}

private extension View {
    /// The white field the shapes sit on.
    func shapeField() -> some View {
        padding(3)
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
            let wide: Set<ShapeKind> = [.ellipse, .rectangle, .roundedRectangle, .leftArrow, .rightArrow,
                                         .roundedCallout, .ovalCallout]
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
