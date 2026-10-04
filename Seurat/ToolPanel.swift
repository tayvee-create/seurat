import SeuratEngine
import SwiftUI

/// A plain stand-in for the tool box and colour box, enough to drive the tools.
/// Milestone 4 replaces it with the retro-styled versions.
struct ToolPanel: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.fixed(30), spacing: 4), GridItem(.fixed(30))], spacing: 4) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    Button { paint.select(tool) } label: {
                        Image(systemName: tool.symbolName)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(paint.tool == tool ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 5))
                    .help(tool.name)
                    .accessibilityLabel(tool.name)
                }
            }

            ToolOptions(paint: paint)

            Spacer()

            VStack(spacing: 6) {
                ColorPicker("Foreground Colour", selection: colorBinding(\.foreground), supportsOpacity: false)
                ColorPicker("Background Colour", selection: colorBinding(\.background), supportsOpacity: false)
                Button("Swap Colours", systemImage: "arrow.up.arrow.down") { paint.swapColors() }
                    .buttonStyle(.borderless)
            }
            .labelsHidden()
            .labelStyle(.iconOnly)
        }
        .padding(.vertical, 10)
        .frame(width: 80)
        .background(.bar)
    }

    private func colorBinding(_ keyPath: WritableKeyPath<ToolSettings, Color32>) -> Binding<CGColor> {
        Binding {
            paint.settings[keyPath: keyPath].cgColor
        } set: { newValue in
            if let color = Color32(cgColor: newValue) { paint.settings[keyPath: keyPath] = color }
        }
    }
}

/// The options box under the tools: fill modes for shapes, line widths for Line
/// and shapes, sizes for Eraser.
private struct ToolOptions: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        VStack(spacing: 2) {
            if paint.tool.shapeKind != nil {
                ForEach(FillMode.allCases, id: \.self) { style in
                    option(isSelected: paint.settings.fillMode == style, label: style.name) {
                        paint.settings.fillMode = style
                    } content: {
                        FillModeSwatch(style: style)
                    }
                }
                Divider().padding(.vertical, 4)
            }
            if paint.tool.usesLineWidth {
                ForEach(ToolSettings.lineWidths, id: \.self) { width in
                    option(isSelected: paint.settings.lineWidth == width, label: "\(width) px line") {
                        paint.settings.lineWidth = width
                    } content: {
                        Rectangle().frame(width: 40, height: CGFloat(width))
                    }
                }
            }
            if paint.tool == .eraser {
                ForEach(ToolSettings.eraserSizes, id: \.self) { size in
                    option(isSelected: paint.settings.eraserSize == size, label: "\(size) px eraser") {
                        paint.settings.eraserSize = size
                    } content: {
                        Rectangle().frame(width: CGFloat(size), height: CGFloat(size))
                    }
                }
            }
        }
        .frame(width: 64)
    }

    private func option(isSelected: Bool, label: String, action: @escaping () -> Void,
                        @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            content()
                .frame(width: 60, height: 16)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? Color.accentColor : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension Tool {
    var symbolName: String {
        switch self {
        case .eraser: "eraser"
        case .fill: "drop.fill"
        case .pickColor: "eyedropper"
        case .pencil: "pencil"
        case .line: "line.diagonal"
        case .rectangle: "rectangle"
        case .ellipse: "oval"
        case .roundedRectangle: "app"
        }
    }
}

extension FillMode {
    var name: String {
        switch self {
        case .outline: "Outline"
        case .outlineAndFill: "Outline and fill"
        case .fill: "Fill"
        }
    }
}

/// The little rectangles Paint uses to show each fill style.
private struct FillModeSwatch: View {
    let style: FillMode

    var body: some View {
        let shape = Rectangle()
        switch style {
        case .outline:
            shape.stroke(lineWidth: 1).frame(width: 36, height: 10)
        case .outlineAndFill:
            shape.fill(.gray).overlay(shape.stroke(lineWidth: 1)).frame(width: 36, height: 10)
        case .fill:
            shape.fill(.gray).frame(width: 36, height: 10)
        }
    }
}
