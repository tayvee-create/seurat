import SeuratEngine
import SwiftUI

/// The current tool, colours and tool options for one window.
final class PaintState: ObservableObject {
    @Published private(set) var tool: Tool = .pencil
    @Published var settings = ToolSettings()

    /// Pick Colour is a one-shot tool: Paint drops you back into whatever you were
    /// using before once you've picked.
    private var toolBeforePicking: Tool = .pencil

    func select(_ newTool: Tool) {
        if newTool == .pickColor, tool != .pickColor {
            toolBeforePicking = tool
        }
        tool = newTool
    }

    func applyPicked(_ color: Color32, for button: PointerButton) {
        switch button {
        case .primary: settings.foreground = color
        case .secondary: settings.background = color
        }
        tool = toolBeforePicking
    }

    func swapColors() {
        (settings.foreground, settings.background) = (settings.background, settings.foreground)
    }
}
