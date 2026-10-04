@testable import SeuratEngine

extension ToolSettings {
    /// Settings with smoothing off, for tests that check exact pixels.
    static var pixelSharp: ToolSettings {
        var settings = ToolSettings()
        settings.smoothEdges = false
        return settings
    }
}

extension Bitmap {
    /// Draws a shape the way a user would: press at the first point, drag through
    /// the rest, release. Returns the session, still open for editing.
    @discardableResult
    mutating func dragShape(_ tool: Tool, _ points: PixelPoint..., settings: ToolSettings,
                            button: PointerButton = .primary) -> ShapeSession {
        var session = ShapeSession(tool: tool, button: button, at: points[0], original: self)
        for point in points.dropFirst() {
            session.drag(to: point)
            self = session.rendered(with: settings)
        }
        session.release()
        self = session.rendered(with: settings)
        return session
    }
}
