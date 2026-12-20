import SeuratEngine
import SwiftUI

/// Colour 1 and Colour 2 with their hex codes, the palette, the custom colours
/// and Edit colours. In a narrow window the palette and custom colours fold into a
/// button that shows them in a popover.
struct ColorsGroup: View {
    @ObservedObject var paint: PaintState
    @Environment(\.toolbarLayout) private var layout
    @State private var showsPalettePopover = false

    /// The standard two rows of ten.
    static let palette: [[Color32]] = [
        [0x000000, 0x7F7F7F, 0x880015, 0xED1C24, 0xFF7F27, 0xFFF200, 0x22B14C, 0x00A2E8, 0x3F48CC, 0xA349A4],
        [0xFFFFFF, 0xC3C3C3, 0xB97A57, 0xFFAEC9, 0xFFC90E, 0xEFE4B0, 0xB5E61D, 0x99D9EA, 0x7092BE, 0xC8BFE7],
    ].map { row in row.map { Color32(argb: 0xFF00_0000 | $0) } }

    /// The toolbar shows the most recent custom colours in one row of ten.
    static let customSlots = 10

    /// The palette swatches: the Edit colours dialog's rounded rectangles, a little smaller.
    private static let swatch = CGSize(width: 18, height: 14)

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                slotButton(.one, title: "Colour 1", color: paint.settings.foreground)
                slotButton(.two, title: "Colour 2", color: paint.settings.background)
            }
            if layout == .regular {
                paletteGrid
            } else {
                foldedPalette
            }
            EditColorsButton(paint: paint)
        }
    }

    /// A colour slot: a rounded square with its hex code underneath; the active one
    /// is outlined. The code is ordinary text, so it can be selected and copied
    /// (double-click it, then ⌘C), and right-clicking the circle copies it too.
    private func slotButton(_ slot: PaintState.ColorSlot, title: String, color: Color32) -> some View {
        let isActive = paint.activeSlot == slot
        return VStack(spacing: 5) {
            Button { paint.activeSlot = slot } label: {
                RoundedSwatch(color: color, cornerRadius: 5)
                    .frame(width: 34, height: 26)
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isActive ? Color.accentColor : .clear, lineWidth: 2))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("\(title): \(color.hexString). Click to choose colours for it; right-click to copy the code.")
            .accessibilityLabel("\(title), \(color.hexString)")
            .contextMenu {
                Button("Copy hex code \(color.hexString)") { Clipboard.write(text: color.hexString) }
            }
            if layout < .tight {
                Text(color.hexString)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .fixedSize()
                    .textSelection(.enabled)
            }
        }
        .frame(width: layout >= .tight ? 40 : 58)
    }

    /// The folded palette: a few of its colours, with the arrow for the rest.
    private var foldedPalette: some View {
        Button { showsPalettePopover = true } label: {
            ToolbarLargeLabel {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    ForEach(0..<2, id: \.self) { row in
                        GridRow {
                            ForEach([3, 5, 7], id: \.self) { column in
                                RoundedSwatch(color: Self.palette[row][column], cornerRadius: 2)
                                    .frame(width: 8, height: 8)
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .help("Palette and custom colours")
        .accessibilityLabel("Palette and custom colours")
        .popover(isPresented: $showsPalettePopover, arrowEdge: .bottom) {
            paletteGrid
                .padding(10)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(RibbonStyle.background)
        }
    }

    private var paletteGrid: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(Self.palette.indices, id: \.self) { row in
                GridRow {
                    ForEach(Self.palette[row], id: \.argb) { color in
                        paletteButton(color)
                    }
                }
            }
            GridRow {
                let recent = Array(paint.customColors.suffix(Self.customSlots))
                ForEach(0..<Self.customSlots, id: \.self) { index in
                    if index < recent.count {
                        paletteButton(recent[index])
                    } else {
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(RibbonStyle.swatchBorder, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(width: Self.swatch.width, height: Self.swatch.height)
                            .help("Custom colours you pick or mix appear here")
                    }
                }
            }
        }
    }

    private func paletteButton(_ color: Color32) -> some View {
        Button {
            paint.choose(color)
            showsPalettePopover = false
        } label: {
            RoundedSwatch(color: color)
                .frame(width: Self.swatch.width, height: Self.swatch.height)
                .padding(1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-1)
        .help(color.hexString)
        .accessibilityLabel("Colour \(color.hexString)")
    }
}

/// A colour square with softly rounded corners and a faint edge, for the dialogs.
struct Swatch: View {
    let color: Color32

    var body: some View {
        RoundedSwatch(color: color)
    }
}

/// Opens the Edit Colours dialog: attached to the window on the Mac, as a popover on iPad.
struct EditColorsButton: View {
    @ObservedObject var paint: PaintState
    @State private var isPresented = false

    var body: some View {
        Button { isPresented = true } label: {
            Circle()
                .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                .overlay(Circle().fill(RibbonStyle.background).padding(7))
                .overlay(Image(systemName: "plus").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary))
                .frame(width: 26, height: 26)
                .frame(width: 34, height: 34)
                .ribbonHighlight()
        }
        .buttonStyle(.plain)
        .help("Edit colours")
        .accessibilityLabel("Edit colours")
        #if os(macOS)
        .sheet(isPresented: $isPresented) {
            EditColorsDialog(paint: paint) { isPresented = false }
        }
        #else
        .popover(isPresented: $isPresented) {
            EditColorsDialog(paint: paint) { isPresented = false }
                .presentationBackground(RibbonStyle.background)
        }
        #endif
    }
}
