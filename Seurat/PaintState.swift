import SeuratEngine
import SwiftUI

/// The current tool, colours and tool options for one window.
final class PaintState: ObservableObject {
    enum ColorSlot { case one, two }

    @Published private(set) var tool: Tool = .pencil
    @Published var settings = ToolSettings()
    /// Which of Colour 1 / Colour 2 a click in the palette sets.
    @Published var activeSlot: ColorSlot = .one
    /// Colours added with Edit Colours, oldest first. The Edit Colours dialog shows
    /// all sixteen; the ribbon shows the ten most recent.
    @Published private(set) var customColors: [Color32] = []

    static let customColorLimit = 16
    private static let smoothEdgesKey = "smoothEdges"

    init() {
        settings.smoothEdges = UserDefaults.standard.object(forKey: Self.smoothEdgesKey) as? Bool ?? true
    }

    /// The View tab's Smooth edges setting, remembered between launches.
    var smoothEdges: Bool {
        get { settings.smoothEdges }
        set {
            settings.smoothEdges = newValue
            UserDefaults.standard.set(newValue, forKey: Self.smoothEdgesKey)
        }
    }

    /// The colour picker is a one-shot tool: after picking you're back in the tool
    /// you were using before.
    private var toolBeforePicking: Tool = .pencil

    /// The tool in use before the current one, for Apple Pencil's "switch to previous tool".
    private var previousTool: Tool = .pencil

    func select(_ newTool: Tool) {
        if newTool == .pickColor, tool != .pickColor {
            toolBeforePicking = tool
        }
        if newTool != tool { previousTool = tool }
        tool = newTool
    }

    /// Apple Pencil double-tap or squeeze set to "switch to eraser": eraser and back.
    func toggleEraser() {
        select(tool == .eraser ? previousTool : .eraser)
    }

    /// Apple Pencil double-tap or squeeze set to "switch to previous tool".
    func switchToPreviousTool() {
        select(previousTool)
    }

    /// Picks a brush type and the Brushes tool together.
    func selectBrush(_ kind: BrushKind) {
        settings.brushKind = kind
        select(.brush)
    }

    func applyPicked(_ color: Color32, for button: PointerButton) {
        switch button {
        case .primary: settings.foreground = color
        case .secondary: settings.background = color
        }
        tool = toolBeforePicking
    }

    var activeColor: Color32 {
        activeSlot == .one ? settings.foreground : settings.background
    }

    /// Sets whichever colour slot is selected, as clicking the palette does.
    func choose(_ color: Color32) {
        switch activeSlot {
        case .one: settings.foreground = color
        case .two: settings.background = color
        }
    }

    func addCustomColor(_ color: Color32) {
        customColors.removeAll { $0 == color }
        customColors.append(color)
        if customColors.count > Self.customColorLimit {
            customColors.removeFirst()
        }
    }
}

/// Live readouts for the status bar, kept apart from PaintState so moving the pointer
/// only redraws the status bar, not the ribbon.
final class StatusModel: ObservableObject {
    /// The pixel under the pointer, or nil when it's off the canvas.
    @Published var cursor: PixelPoint?
    /// With the colour picker, the colour under the pointer, shown live in the
    /// status bar's colour readout.
    @Published var colorUnderPointer: Color32?
    /// The size of the selection or shape being drawn or edited.
    @Published var liveSize: PixelSize?
}
