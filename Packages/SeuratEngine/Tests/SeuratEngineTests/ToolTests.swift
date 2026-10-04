import XCTest
@testable import SeuratEngine

final class ToolTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)
    let blue = Color32(red: 0, green: 0, blue: 255)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    private func count(_ color: Color32, in bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 == color.argb }.count
    }

    // MARK: Fill

    func testFloodFillStopsAtBoundary() {
        var bitmap = Bitmap(width: 10, height: 10)
        bitmap.drawLine(from: p(5, 0), to: p(5, 9), color: .black)
        bitmap.floodFill(from: p(0, 0), with: red)
        XCTAssertEqual(count(red, in: bitmap), 50)
        XCTAssertEqual(bitmap[p(6, 5)], .white)
    }

    func testFloodFillIsFourConnected() {
        var bitmap = Bitmap(width: 3, height: 3)
        // A diagonal wall: 4-connected fill must not leak through its corners.
        bitmap.drawLine(from: p(0, 2), to: p(2, 0), color: .black)
        bitmap.floodFill(from: p(0, 0), with: red)
        XCTAssertEqual(count(red, in: bitmap), 3)
        XCTAssertEqual(bitmap[p(2, 2)], .white)
    }

    func testFloodFillReachesAroundObstacles() {
        var bitmap = Bitmap(width: 7, height: 5)
        // A U shape whose inside is only reachable by going down and back up.
        bitmap.drawLine(from: p(2, 0), to: p(2, 3), color: .black)
        bitmap.drawLine(from: p(4, 0), to: p(4, 3), color: .black)
        bitmap.floodFill(from: p(0, 0), with: red)
        XCTAssertEqual(bitmap[p(3, 0)], red)
        XCTAssertEqual(count(.white, in: bitmap), 0)
    }

    func testFillWithSecondaryUsesBackgroundColour() {
        var bitmap = Bitmap(width: 4, height: 4)
        var settings = ToolSettings.pixelSharp
        settings.background = blue
        _ = Stroke(tool: .fill, button: .secondary, settings: settings, at: p(1, 1), on: &bitmap)
        XCTAssertEqual(count(blue, in: bitmap), 16)
    }

    // MARK: Pencil and line

    func testPencilDragLeavesNoGaps() {
        var bitmap = Bitmap(width: 20, height: 5)
        var stroke = Stroke(tool: .pencil, button: .primary, settings: ToolSettings(), at: p(0, 2), on: &bitmap)
        stroke.move(to: p(19, 2), on: &bitmap)
        XCTAssertEqual(count(.black, in: bitmap), 20)
    }

    func testLinePreviewReplacesPreviousPreview() {
        var bitmap = Bitmap(width: 10, height: 10)
        var settings = ToolSettings.pixelSharp
        settings.lineWidth = 1
        var stroke = Stroke(tool: .line, button: .primary, settings: settings, at: p(0, 0), on: &bitmap)
        stroke.move(to: p(9, 0), on: &bitmap)
        stroke.move(to: p(0, 9), on: &bitmap)
        XCTAssertEqual(bitmap[p(9, 0)], .white, "the earlier preview should be gone")
        XCTAssertEqual(count(.black, in: bitmap), 10)
    }

    func testShiftSnapsLines() {
        let origin = p(10, 10)
        XCTAssertEqual(Stroke.snap(p(20, 12), from: origin), p(20, 10))
        XCTAssertEqual(Stroke.snap(p(9, 0), from: origin), p(10, 0))
        XCTAssertEqual(Stroke.snap(p(18, 3), from: origin), p(18, 2))
        XCTAssertEqual(Stroke.snap(p(4, 15), from: origin), p(4, 16))
    }

    func testPenShapes() {
        XCTAssertEqual(Bitmap.penOffsets(diameter: 1).count, 1)
        XCTAssertEqual(Bitmap.penOffsets(diameter: 3).count, 9)
        XCTAssertEqual(Bitmap.penOffsets(diameter: 5).count, 21, "5×5 minus its four corners")
    }

    func testWideLineIsWide() {
        var bitmap = Bitmap(width: 20, height: 20)
        var settings = ToolSettings.pixelSharp
        settings.lineWidth = 3
        var stroke = Stroke(tool: .line, button: .primary, settings: settings, at: p(2, 10), on: &bitmap)
        stroke.move(to: p(17, 10), on: &bitmap)
        for y in 9...11 { XCTAssertEqual(bitmap[p(10, y)], .black) }
        XCTAssertEqual(bitmap[p(10, 12)], .white)
    }

    func testPencilSizesAreSquare() {
        var bitmap = Bitmap(width: 10, height: 10)
        var settings = ToolSettings.pixelSharp
        settings.pencilSize = 3
        _ = Stroke(tool: .pencil, button: .primary, settings: settings, at: p(5, 5), on: &bitmap)
        XCTAssertEqual(count(.black, in: bitmap), 9)
        XCTAssertEqual(bitmap[p(4, 4)], .black)
    }

    func testBrushIsRoundAndFollowsTheDrag() {
        var bitmap = Bitmap(width: 30, height: 30)
        var settings = ToolSettings.pixelSharp
        settings.lineWidth = 5
        var stroke = Stroke(tool: .brush, button: .primary, settings: settings, at: p(5, 15), on: &bitmap)
        stroke.move(to: p(15, 15), on: &bitmap)
        stroke.move(to: p(15, 25), on: &bitmap)
        XCTAssertEqual(bitmap[p(10, 13)], .black, "brush keeps earlier parts of the stroke")
        XCTAssertEqual(bitmap[p(3, 13)], .white, "round pen has no square corners")
        XCTAssertEqual(bitmap[p(15, 25)], .black)
    }

    func testSizesFollowTheTool() {
        var settings = ToolSettings.pixelSharp
        XCTAssertEqual(ToolSettings.sizes(for: .pencil), [1, 2, 3, 4])
        XCTAssertEqual(ToolSettings.sizes(for: .ellipse), [1, 3, 5, 8])
        XCTAssertTrue(ToolSettings.sizes(for: .fill).isEmpty)
        settings.setSize(8, for: .brush)
        XCTAssertEqual(settings.size(for: .line), 8, "brush, line and shapes share a size")
        XCTAssertEqual(settings.size(for: .pencil), 1)
    }

    // MARK: Eraser

    func testEraserPaintsBackgroundSquare() {
        var bitmap = Bitmap(width: 20, height: 20, fill: red)
        var settings = ToolSettings.pixelSharp
        settings.eraserSize = 4
        _ = Stroke(tool: .eraser, button: .primary, settings: settings, at: p(10, 10), on: &bitmap)
        XCTAssertEqual(count(.white, in: bitmap), 16)
        XCTAssertEqual(bitmap[p(8, 8)], .white)
        XCTAssertEqual(bitmap[p(11, 11)], .white)
    }

    func testColourEraserOnlyRemovesForeground() {
        var bitmap = Bitmap(width: 4, height: 4, fill: red)
        bitmap.setPixel(p(1, 1), to: .black)
        var settings = ToolSettings.pixelSharp
        settings.eraserSize = 4
        _ = Stroke(tool: .eraser, button: .secondary, settings: settings, at: p(2, 2), on: &bitmap)
        XCTAssertEqual(bitmap[p(1, 1)], .white)
        XCTAssertEqual(count(red, in: bitmap), 15)
    }

    // MARK: Pick colour

    func testPickColourFollowsPointerWithoutDrawing() {
        var bitmap = Bitmap(width: 4, height: 1)
        bitmap.setPixel(p(3, 0), to: red)
        let before = bitmap
        var stroke = Stroke(tool: .pickColor, button: .primary, settings: ToolSettings(), at: p(0, 0), on: &bitmap)
        XCTAssertEqual(stroke.pickedColor, .white)
        stroke.move(to: p(3, 0), on: &bitmap)
        stroke.move(to: p(9, 0), on: &bitmap)
        XCTAssertEqual(stroke.pickedColor, red, "moving off the image keeps the last colour")
        XCTAssertEqual(bitmap, before)
    }

    func testColourCGColorRoundTrip() {
        let color = Color32(red: 12, green: 200, blue: 77)
        XCTAssertEqual(Color32(cgColor: color.cgColor), color)
    }
}
