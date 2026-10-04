import XCTest
@testable import SeuratEngine

final class SmoothTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)
    let blue = Color32(red: 0, green: 0, blue: 255)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    /// Colours that are neither of the two given: the blended, anti-aliased edge.
    private func blended(in bitmap: Bitmap, excluding colors: Color32...) -> Int {
        bitmap.pixels.filter { pixel in !colors.contains { $0.argb == pixel } }.count
    }

    func testSmoothLineHasSoftEdgesAndSharpModeDoesNot() {
        var smooth = Bitmap(width: 40, height: 40)
        var settings = ToolSettings()
        settings.lineWidth = 3
        var stroke = Stroke(tool: .line, button: .primary, settings: settings, at: p(2, 5), on: &smooth)
        stroke.move(to: p(37, 30), on: &smooth)
        XCTAssertGreaterThan(blended(in: smooth, excluding: .black, .white), 20)
        XCTAssertEqual(smooth[p(20, 18)]?.red ?? 255, 0, accuracy: 60, "middle of the line is solid")

        var sharp = Bitmap(width: 40, height: 40)
        settings.smoothEdges = false
        stroke = Stroke(tool: .line, button: .primary, settings: settings, at: p(2, 5), on: &sharp)
        stroke.move(to: p(37, 30), on: &sharp)
        XCTAssertEqual(blended(in: sharp, excluding: .black, .white), 0)
    }

    func testSmoothDrawingKeepsTheImageOpaque() {
        var bitmap = Bitmap(width: 30, height: 30)
        bitmap.drawSmoothShape(.ellipse, in: PixelRect(p(2, 2), p(27, 20)), outline: red, fill: blue, lineWidth: 3)
        bitmap.drawSmoothPath(through: [p(0, 29), p(29, 0)], color: .black, width: 5)
        XCTAssertTrue(bitmap.pixels.allSatisfy { $0 >> 24 == 0xFF })
    }

    func testSmoothShapeStaysInsideItsRectangle() {
        var bitmap = Bitmap(width: 30, height: 30)
        bitmap.drawSmoothShape(.ellipse, in: PixelRect(p(5, 5), p(24, 24)), outline: red, fill: nil, lineWidth: 8)
        for y in 0..<30 {
            for x in 0..<30 where x < 5 || x > 24 || y < 5 || y > 24 {
                XCTAssertEqual(bitmap[p(x, y)], .white, "\(x),\(y) is outside the dragged rectangle")
            }
        }
        XCTAssertEqual(bitmap[p(14, 14)], .white, "outline only, so the middle is untouched")
        XCTAssertEqual(bitmap[p(14, 7)], red, "the 8 px outline is solid in its middle")
    }

    func testSmoothFillWithOutline() {
        var bitmap = Bitmap(width: 30, height: 30)
        bitmap.drawSmoothShape(.rectangle, in: PixelRect(p(2, 2), p(27, 27)), outline: red, fill: blue, lineWidth: 3)
        XCTAssertEqual(bitmap[p(15, 15)], blue)
        XCTAssertEqual(bitmap[p(3, 15)], red)
        XCTAssertEqual(bitmap[p(1, 15)], .white)
    }

    func testSmoothBrushTapMakesADot() {
        var bitmap = Bitmap(width: 20, height: 20)
        var settings = ToolSettings()
        settings.lineWidth = 8
        _ = Stroke(tool: .brush, button: .primary, settings: settings, at: p(10, 10), on: &bitmap)
        XCTAssertEqual(bitmap[p(10, 10)], .black)
        XCTAssertEqual(bitmap[p(0, 0)], .white)
    }

    func testSmoothBrushKeepsEveryPartOfTheStroke() {
        var bitmap = Bitmap(width: 40, height: 40)
        var settings = ToolSettings()
        settings.lineWidth = 5
        var stroke = Stroke(tool: .brush, button: .primary, settings: settings, at: p(5, 5), on: &bitmap)
        stroke.move(to: p(30, 5), on: &bitmap)
        stroke.move(to: p(30, 30), on: &bitmap)
        XCTAssertEqual(bitmap[p(15, 5)], .black)
        XCTAssertEqual(bitmap[p(30, 20)], .black)
        XCTAssertEqual(bitmap[p(15, 20)], .white)
    }
}
