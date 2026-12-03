import SeuratEngine
import SwiftUI

struct ColorsGroup: View {
    @ObservedObject var paint: PaintState

    /// The standard two rows of ten.
    static let palette: [[Color32]] = [
        [0x000000, 0x7F7F7F, 0x880015, 0xED1C24, 0xFF7F27, 0xFFF200, 0x22B14C, 0x00A2E8, 0x3F48CC, 0xA349A4],
        [0xFFFFFF, 0xC3C3C3, 0xB97A57, 0xFFAEC9, 0xFFC90E, 0xEFE4B0, 0xB5E61D, 0x99D9EA, 0x7092BE, 0xC8BFE7],
    ].map { row in row.map { Color32(argb: 0xFF00_0000 | $0) } }

    /// The ribbon shows the most recent custom colours in one row of ten.
    static let customSlots = 10

    var body: some View {
        RibbonGroup(title: "Colours") {
            HStack(alignment: .top, spacing: 4) {
                slotButton(.one, title: "Colour\n1", color: paint.settings.foreground, swatchSize: 32)
                slotButton(.two, title: "Colour\n2", color: paint.settings.background, swatchSize: 24)
                paletteGrid
                EditColorsButton(paint: paint)
                #if os(macOS)
                PickFromScreenButton(paint: paint)
                #endif
            }
        }
    }

    private func slotButton(_ slot: PaintState.ColorSlot, title: String, color: Color32, swatchSize: CGFloat) -> some View {
        RibbonLargeButton(title: title, isSelected: paint.activeSlot == slot, action: { paint.activeSlot = slot }) {
            Swatch(color: color)
                .frame(width: swatchSize, height: swatchSize)
                .frame(width: 32, height: 32)
        }
    }

    private var paletteGrid: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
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
                        Rectangle()
                            .fill(RibbonStyle.tabBackground)
                            .overlay(Rectangle().strokeBorder(RibbonStyle.separator))
                            .frame(width: 20, height: 20)
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private func paletteButton(_ color: Color32) -> some View {
        Button { paint.choose(color) } label: {
            Swatch(color: color).frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .help(color.hexString)
        .accessibilityLabel("Colour \(color.hexString)")
    }
}

/// A flat colour square with a thin border.
struct Swatch: View {
    let color: Color32

    var body: some View {
        Rectangle()
            .fill(Color(cgColor: color.cgColor))
            .overlay(Rectangle().strokeBorder(RibbonStyle.swatchBorder, lineWidth: 1))
    }
}

/// Opens the Edit Colours dialog: attached to the window on the Mac, as a popover on iPad.
struct EditColorsButton: View {
    @ObservedObject var paint: PaintState
    @State private var isPresented = false

    var body: some View {
        RibbonLargeButton(title: "Edit\ncolours", action: { isPresented = true }) {
            RibbonIcon(kind: .editColors)
        }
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

#if os(macOS)
/// Picks a colour from anywhere on screen (another app, a website, the desktop)
/// with macOS's magnifier, into the selected colour slot and the custom colours.
struct PickFromScreenButton: View {
    @ObservedObject var paint: PaintState

    var body: some View {
        RibbonLargeButton(title: "Pick from\nscreen", action: pick) {
            Image(systemName: "eyedropper.full")
                .font(.system(size: 22))
                .foregroundStyle(Color.accentColor)
        }
        .help("Pick a colour from anywhere on the screen, even another app. Press Escape to stop.")
    }

    private func pick() {
        NSColorSampler().show { picked in
            guard let rgb = picked?.usingColorSpace(.sRGB) else { return }
            func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
            let color = Color32(red: byte(rgb.redComponent), green: byte(rgb.greenComponent), blue: byte(rgb.blueComponent))
            paint.choose(color)
            paint.addCustomColor(color)
        }
    }
}
#endif
