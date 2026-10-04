import SeuratEngine
import SwiftUI

struct ColorsGroup: View {
    @ObservedObject var paint: PaintState

    /// The standard two rows of ten.
    static let palette: [[Color32]] = [
        [0x000000, 0x7F7F7F, 0x880015, 0xED1C24, 0xFF7F27, 0xFFF200, 0x22B14C, 0x00A2E8, 0x3F48CC, 0xA349A4],
        [0xFFFFFF, 0xC3C3C3, 0xB97A57, 0xFFAEC9, 0xFFC90E, 0xEFE4B0, 0xB5E61D, 0x99D9EA, 0x7092BE, 0xC8BFE7],
    ].map { row in row.map { Color32(argb: 0xFF00_0000 | $0) } }

    var body: some View {
        RibbonGroup(title: "Colours") {
            HStack(alignment: .top, spacing: 4) {
                slotButton(.one, title: "Colour\n1", color: paint.settings.foreground, swatchSize: 32)
                slotButton(.two, title: "Colour\n2", color: paint.settings.background, swatchSize: 24)
                paletteGrid
                EditColorsButton(paint: paint)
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
                ForEach(0..<PaintState.customColorLimit, id: \.self) { index in
                    if index < paint.customColors.count {
                        paletteButton(paint.customColors[index])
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

/// Opens the system colour picker. Changes apply live to the selected colour slot,
/// and the final choice is added to the custom colours row.
struct EditColorsButton: View {
    @ObservedObject var paint: PaintState
    #if os(macOS)
    @StateObject private var panel = ColorPanelController()
    #else
    @State private var isPresented = false
    @State private var picked: Color32?
    #endif

    var body: some View {
        RibbonLargeButton(title: "Edit\ncolours", action: open) {
            RoundedRectangle(cornerRadius: 3)
                .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                .overlay(RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [.white.opacity(0.7), .clear, .black.opacity(0.4)],
                                                                               startPoint: .top, endPoint: .bottom)))
                .frame(width: 28, height: 28)
        }
        #if os(iOS)
        .popover(isPresented: $isPresented) {
            SystemColorPicker(initial: paint.activeColor) { color in
                picked = color
                paint.choose(color)
            } onFinish: {
                isPresented = false
            }
            .frame(minWidth: 320, minHeight: 480)
        }
        // The popover can also close by tapping outside it, so record the custom
        // colour whenever it goes away rather than only on the picker's Done.
        .onChange(of: isPresented) { _, presented in
            if !presented, let picked {
                paint.addCustomColor(picked)
                self.picked = nil
            }
        }
        #endif
    }

    private func open() {
        #if os(macOS)
        panel.show(initial: paint.activeColor, onChange: { paint.choose($0) }, onClose: { paint.addCustomColor($0) })
        #else
        isPresented = true
        #endif
    }
}

#if os(macOS)
/// Drives the shared NSColorPanel for one window's Edit Colours button.
final class ColorPanelController: NSObject, ObservableObject {
    private var onChange: ((Color32) -> Void)?
    private var onClose: ((Color32) -> Void)?
    private var lastColor: Color32?
    private var closeObserver: NSObjectProtocol?

    func show(initial: Color32, onChange: @escaping (Color32) -> Void, onClose: @escaping (Color32) -> Void) {
        self.onChange = onChange
        self.onClose = onClose
        lastColor = nil
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = NSColor(cgColor: initial.cgColor) ?? .black
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        closeObserver.map(NotificationCenter.default.removeObserver)
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
            self?.panelClosed()
        }
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        guard let color = Color32(cgColor: sender.color.cgColor) else { return }
        lastColor = color
        onChange?(color)
    }

    private func panelClosed() {
        if let lastColor { onClose?(lastColor) }
        NSColorPanel.shared.setTarget(nil)
        closeObserver.map(NotificationCenter.default.removeObserver)
        closeObserver = nil
    }
}
#else
/// UIColorPickerViewController for SwiftUI.
struct SystemColorPicker: UIViewControllerRepresentable {
    let initial: Color32
    let onChange: (Color32) -> Void
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(cgColor: initial.cgColor)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        var parent: SystemColorPicker

        init(_ parent: SystemColorPicker) {
            self.parent = parent
        }

        func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            guard let color = Color32(cgColor: color.cgColor) else { return }
            parent.onChange(color)
        }

        func colorPickerViewControllerDidFinish(_ picker: UIColorPickerViewController) {
            parent.onFinish()
        }
    }
}
#endif

extension Color32 {
    var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }
}
