import XCTest
@testable import SeuratEngine

final class ShapeTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)
    let blue = Color32(red: 0, green: 0, blue: 255)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    private func count(_ color: Color32, in bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 == color.argb }.count
    }

    /// True if the outline fully encloses the centre: filling from the corner of the
    /// image (outside the shape) must not reach it.
    private func isClosed(_ bitmap: Bitmap, centre: PixelPoint) -> Bool {
        var probe = bitmap
        probe.floodFill(from: p(0, 0), with: blue)
        return probe[centre] != blue
    }

    func testRectangleOutline() {
        var bitmap = Bitmap(width: 12, height: 12)
        bitmap.drawShape(.rectangle, in: PixelRect(p(1, 1), p(10, 6)), outline: red, fill: nil)
        XCTAssertEqual(count(red, in: bitmap), 2 * 10 + 2 * 4)
        XCTAssertEqual(bitmap[p(1, 1)], red)
        XCTAssertEqual(bitmap[p(10, 6)], red)
        XCTAssertEqual(bitmap[p(5, 3)], .white)
    }

    func testThickOutlineGrowsInwards() {
        var bitmap = Bitmap(width: 12, height: 12)
        bitmap.drawShape(.rectangle, in: PixelRect(p(1, 1), p(10, 10)), outline: red, fill: nil, lineWidth: 3)
        XCTAssertEqual(bitmap[p(0, 0)], .white, "nothing outside the dragged rectangle")
        XCTAssertEqual(bitmap[p(3, 5)], red)
        XCTAssertEqual(bitmap[p(4, 5)], .white)
        XCTAssertEqual(count(red, in: bitmap), 100 - 16)
    }

    func testOutlineAndFillUsesBothColours() {
        var bitmap = Bitmap(width: 10, height: 10)
        bitmap.drawShape(.rectangle, in: PixelRect(p(0, 0), p(9, 9)), outline: red, fill: blue)
        XCTAssertEqual(count(red, in: bitmap), 36)
        XCTAssertEqual(count(blue, in: bitmap), 64)
    }

    func testFillOnlyIsSolid() {
        var bitmap = Bitmap(width: 10, height: 10)
        bitmap.drawShape(.rectangle, in: PixelRect(p(2, 2), p(7, 7)), outline: nil, fill: red)
        XCTAssertEqual(count(red, in: bitmap), 36)
    }

    func testEllipseOutlinesAreClosedAndSymmetric() {
        for (w, h) in [(5, 5), (20, 20), (40, 12), (9, 31), (101, 64)] {
            var bitmap = Bitmap(width: w + 4, height: h + 4)
            let rect = PixelRect(p(2, 2), p(w + 1, h + 1))
            bitmap.drawShape(.ellipse, in: rect, outline: red, fill: nil)
            XCTAssertTrue(isClosed(bitmap, centre: p(2 + w / 2, 2 + h / 2)), "\(w)×\(h) outline has a gap")
            XCTAssertEqual(bitmap[p(2, 2)], .white, "\(w)×\(h) corner should be outside")
            for y in 0..<bitmap.height {
                for x in 0..<bitmap.width {
                    XCTAssertEqual(bitmap[p(x, y)], bitmap[p(bitmap.width - 1 - x, y)], "\(w)×\(h) not mirrored at \(x),\(y)")
                }
            }
        }
    }

    func testRoundedRectangleHasRoundCornersAndStraightSides() {
        var bitmap = Bitmap(width: 44, height: 44)
        let rect = PixelRect(p(2, 2), p(41, 41))
        bitmap.drawShape(.roundedRectangle, in: rect, outline: red, fill: nil)
        XCTAssertEqual(bitmap[p(2, 2)], .white)
        XCTAssertEqual(bitmap[p(21, 2)], red)
        XCTAssertEqual(bitmap[p(2, 21)], red)
        XCTAssertTrue(isClosed(bitmap, centre: p(21, 21)))
    }

    func testTinyShapesStillDraw() {
        var bitmap = Bitmap(width: 3, height: 3)
        bitmap.drawShape(.ellipse, in: PixelRect(p(1, 1), p(1, 1)), outline: red, fill: nil, lineWidth: 5)
        XCTAssertEqual(count(red, in: bitmap), 1)
    }

    // MARK: Through Stroke

    func testShapeStrokeRedrawsPreviewAndSwapsColoursOnSecondary() {
        var bitmap = Bitmap(width: 20, height: 20)
        var settings = ToolSettings.pixelSharp
        settings.foreground = red
        settings.background = blue
        settings.shapeFill = true
        var stroke = Stroke(tool: .rectangle, button: .secondary, settings: settings, at: p(0, 0), on: &bitmap)
        stroke.move(to: p(19, 19), on: &bitmap)
        stroke.move(to: p(9, 9), on: &bitmap)
        XCTAssertEqual(bitmap[p(19, 19)], .white, "the earlier preview should be gone")
        XCTAssertEqual(bitmap[p(0, 0)], blue, "right-drag outlines with the background colour")
        XCTAssertEqual(bitmap[p(5, 5)], red, "and fills with the foreground colour")
    }

    func testOutlineAndFillOptions() {
        var settings = ToolSettings.pixelSharp
        settings.foreground = red
        settings.background = blue
        settings.shapeOutline = false
        settings.shapeFill = true
        XCTAssertTrue(settings.shapeColors(for: .primary) == (nil, blue), "fill only uses Colour 2")
        settings.shapeOutline = true
        XCTAssertTrue(settings.shapeColors(for: .secondary) == (blue, red))
    }

    func testShiftMakesSquares() {
        XCTAssertEqual(Stroke.square(p(10, 4), from: p(0, 0)), p(10, 10))
        XCTAssertEqual(Stroke.square(p(-3, 8), from: p(0, 0)), p(-8, 8))
    }
}
