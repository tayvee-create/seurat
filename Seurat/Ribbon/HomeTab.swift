import SeuratEngine
import SwiftUI

struct HomeTab: View {
    @ObservedObject var paint: PaintState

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

    // Clipboard and Image arrive with selection in milestone 7; shown disabled until then.

    private var clipboard: some View {
        RibbonGroup(title: "Clipboard") {
            HStack(alignment: .top, spacing: 2) {
                RibbonLargeButton(title: "Paste", isEnabled: false, showsMenuIndicator: true, action: {}) {
                    Image(systemName: "doc.on.clipboard").font(.system(size: 24))
                }
                VStack(alignment: .leading, spacing: 2) {
                    RibbonSmallButton(title: "Cut", systemImage: "scissors", isEnabled: false, action: {})
                    RibbonSmallButton(title: "Copy", systemImage: "doc.on.doc", isEnabled: false, action: {})
                }
            }
        }
    }

    private var image: some View {
        RibbonGroup(title: "Image") {
            HStack(alignment: .top, spacing: 2) {
                RibbonLargeButton(title: "Select", isEnabled: false, showsMenuIndicator: true, action: {}) {
                    Image(systemName: "rectangle.dashed").font(.system(size: 26))
                }
                VStack(alignment: .leading, spacing: 2) {
                    RibbonSmallButton(title: "Crop", systemImage: "crop", isEnabled: false, action: {})
                    RibbonSmallButton(title: "Resize", systemImage: "arrow.up.left.and.arrow.down.right", isEnabled: false, action: {})
                    RibbonSmallButton(title: "Rotate", systemImage: "rotate.right", isEnabled: false, action: {})
                }
            }
        }
    }

    private var tools: some View {
        RibbonGroup(title: "Tools") {
            Grid(horizontalSpacing: 2, verticalSpacing: 4) {
                GridRow {
                    toolButton(.pencil, systemImage: "pencil", tint: .orange)
                    toolButton(.fill, systemImage: "drop.fill", tint: .blue)
                    RibbonSmallButton(title: "Text", systemImage: "textformat", showsTitle: false, isEnabled: false, action: {})
                }
                GridRow {
                    toolButton(.eraser, systemImage: "eraser.fill", tint: .pink)
                    toolButton(.pickColor, systemImage: "eyedropper", tint: .teal)
                    RibbonSmallButton(title: "Magnifier", systemImage: "magnifyingglass", showsTitle: false, isEnabled: false, action: {})
                }
            }
        }
    }

    private var brushes: some View {
        RibbonGroup(title: "") {
            RibbonLargeButton(title: "Brushes", isSelected: paint.tool == .brush, action: { paint.select(.brush) }) {
                Image(systemName: "paintbrush.pointed.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.orange)
            }
        }
    }

    private func toolButton(_ tool: Tool, systemImage: String, tint: Color) -> some View {
        RibbonSmallButton(title: tool.name, systemImage: systemImage, showsTitle: false,
                          isSelected: paint.tool == tool, tint: tint) {
            paint.select(tool)
        }
    }
}

/// The shape gallery plus the Outline and Fill menus.
private struct ShapesGroup: View {
    @ObservedObject var paint: PaintState

    /// Milestone 6 fills out the gallery with the rest of the core shapes.
    private let shapes: [Tool] = [.line, .ellipse, .rectangle, .roundedRectangle]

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
                    optionMenu(title: "Outline", systemImage: "pencil.line", isOn: $paint.settings.shapeOutline,
                               offLabel: "No outline", isEnabled: paint.tool.shapeKind != nil)
                    optionMenu(title: "Fill", systemImage: "drop.halffull", isOn: $paint.settings.shapeFill,
                               offLabel: "No fill", isEnabled: paint.tool.shapeKind != nil)
                }
            }
        }
    }

    private func optionMenu(title: String, systemImage: String, isOn: Binding<Bool>, offLabel: String, isEnabled: Bool) -> some View {
        Menu {
            Picker(title, selection: isOn) {
                Text(offLabel).tag(false)
                Text("Solid colour").tag(true)
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: systemImage).frame(width: 20, height: 20)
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

/// Small line-art previews for the shape gallery.
struct ShapeIcon: View {
    let tool: Tool

    var body: some View {
        Group {
            switch tool {
            case .line:
                Path { path in
                    path.move(to: CGPoint(x: 4, y: 4))
                    path.addLine(to: CGPoint(x: 18, y: 18))
                }
                .stroke(lineWidth: 1.2)
            case .ellipse:
                Ellipse().stroke(lineWidth: 1.2).padding(EdgeInsets(top: 5, leading: 3, bottom: 5, trailing: 3))
            case .rectangle:
                Rectangle().stroke(lineWidth: 1.2).padding(EdgeInsets(top: 5, leading: 3, bottom: 5, trailing: 3))
            case .roundedRectangle:
                RoundedRectangle(cornerRadius: 4).stroke(lineWidth: 1.2).padding(EdgeInsets(top: 5, leading: 3, bottom: 5, trailing: 3))
            default:
                EmptyView()
            }
        }
        .foregroundStyle(Color.accentColor)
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
