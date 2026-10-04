@testable import SeuratEngine

extension ToolSettings {
    /// Settings with smoothing off, for tests that check exact pixels.
    static var pixelSharp: ToolSettings {
        var settings = ToolSettings()
        settings.smoothEdges = false
        return settings
    }
}
