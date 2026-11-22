import SeuratEngine
import SwiftUI

struct HomeTab: View {
    @ObservedObject var paint: PaintState
    @ObservedObject var editor: CanvasEditor
    @Binding var showsResizeDialog: Bool
    @Binding var importsImage: Bool
    @State private var showsBrushes = false

    var body: some View {
        HStack(spacing: 0) {
            clipboard
            image
            tools
            brushes
            ShapesGroup(paint: paint)
            SizeGroup(paint: paint)
            ColorsGroup(paint: paint)
        }
    }

    private var clipboard: some View {
        RibbonGroup(title: "Clipboard") {
            HStack(alignment: .top, spacing: 2) {
                ribbonMenu {
                    Button("Paste") { editor.pasteFromClipboard() }
                    Button("Paste from…") { importsImage = true }
                } label: {
                    RibbonLargeButton(title: "Paste", showsMenuIndicator: true, action: {}) { RibbonIcon(kind: .paste) }.label
                }
                VStack(alignment: .leading, spacing: 2) {
                    RibbonSmallButton(title: "Cut", isEnabled: editor.hasSelection, action: editor.cut) { RibbonIcon(kind: .cut) }
                    RibbonSmallButton(title: "Copy", isEnabled: editor.hasSelection, action: editor.copy) { RibbonIcon(kind: .copy) }
                }
            }
        }
    }

    private var image: some View {
        RibbonGroup(title: "Image") {
            HStack(alignment: .top, spacing: 2) {
                ribbonMenu {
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
                } label: {
                    RibbonLargeButton(title: "Select", isSelected: paint.tool.isSelection, showsMenuIndicator: true, action: {}) {
                        RibbonIcon(kind: .select)
                    }
                    .label
                }
                VStack(alignment: .leading, spacing: 2) {
                    RibbonSmallButton(title: "Crop", isEnabled: editor.hasSelection, action: editor.crop) { RibbonIcon(kind: .crop) }
                    RibbonSmallButton(title: "Resize", action: { showsResizeDialog = true }) { RibbonIcon(kind: .resize) }
                    ribbonMenu {
                        Button("Rotate right 90°") { editor.transform("Rotate") { $0.rotated(.right) } }
                        Button("Rotate left 90°") { editor.transform("Rotate") { $0.rotated(.left) } }
                        Button("Rotate 180°") { editor.transform("Rotate") { $0.rotated(.halfTurn) } }
                        Divider()
                        Button("Flip vertical") { editor.transform("Flip") { $0.flipped(horizontally: false) } }
                        Button("Flip horizontal") { editor.transform("Flip") { $0.flipped(horizontally: true) } }
                    } label: {
                        RibbonSmallButtonLabel(title: "Rotate", showsMenuIndicator: true) { RibbonIcon(kind: .rotate) }
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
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
        }
    }

    /// A ribbon button that opens a menu.
    private func ribbonMenu<Items: View, Label: View>(@ViewBuilder items: () -> Items, @ViewBuilder label: () -> Label) -> some View {
        Menu(content: items, label: label)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var tools: some View {
        RibbonGroup(title: "Tools") {
            Grid(horizontalSpacing: 2, verticalSpacing: 4) {
                GridRow {
                    toolButton(.pencil, icon: .pencil)
                    toolButton(.fill, icon: .fill)
                    toolButton(.text, icon: .text)
                }
                GridRow {
                    toolButton(.eraser, icon: .eraser)
                    toolButton(.pickColor, icon: .colorPicker)
                    toolButton(.magnifier, icon: .magnifier)
                }
            }
        }
    }

    /// Click to paint with the current brush; the menu picks a different brush type.
    private var brushes: some View {
        RibbonGroup(title: "") {
            RibbonLargeButton(title: "Brushes", isSelected: paint.tool == .brush, showsMenuIndicator: true) {
                showsBrushes = true
            } icon: {
                RibbonIcon(kind: .brushes)
            }
            .popover(isPresented: $showsBrushes, arrowEdge: .top) {
                BrushGallery(paint: paint) { showsBrushes = false }
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(RibbonStyle.background)
            }
        }
    }

    private func toolButton(_ tool: Tool, icon: RibbonIcon.Kind) -> some View {
        RibbonSmallButton(title: tool.name, showsTitle: false, isSelected: paint.tool == tool) {
            paint.select(tool)
        } icon: {
            RibbonIcon(kind: icon)
        }
    }
}

/// The shape gallery plus the Outline and Fill menus.
private struct ShapesGroup: View {
    @ObservedObject var paint: PaintState

    private let shapes = Tool.shapes

    var body: some View {
        RibbonGroup(title: "Shapes") {
            HStack(alignment: .top, spacing: 6) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 2), count: 7), spacing: 2) {
                    ForEach(shapes, id: \.self) { tool in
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
                .frame(width: 172, height: 70, alignment: .topLeading)
                .background(RibbonStyle.tabBackground)
                .overlay(Rectangle().strokeBorder(RibbonStyle.separator))

                VStack(alignment: .leading, spacing: 2) {
                    optionMenu(title: "Outline", icon: .outline, isOn: $paint.settings.shapeOutline,
                               offLabel: "No outline", isEnabled: paint.tool.isClosedShape)
                    optionMenu(title: "Fill", icon: .shapeFill, isOn: $paint.settings.shapeFill,
                               offLabel: "No fill", isEnabled: paint.tool.isClosedShape)
                }
            }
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
private struct SizeGroup: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        let sizes = ToolSettings.sizes(for: paint.tool)
        RibbonGroup(title: "") {
            Menu {
                Picker("Size", selection: sizeBinding) {
                    ForEach(sizes, id: \.self) { size in
                        Text("\(size) px").tag(size)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                RibbonLargeButton(title: "Size", isEnabled: !sizes.isEmpty, showsMenuIndicator: true, action: {}) {
                    VStack(spacing: 3) {
                        ForEach([1.0, 2, 3, 5], id: \.self) { height in
                            Rectangle().frame(width: 28, height: height)
                        }
                    }
                }
                .label
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(sizes.isEmpty)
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
