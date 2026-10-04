import XCTest
@testable import SeuratEngine

final class SelectionTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)
    let blue = Color32(red: 0, green: 0, blue: 255)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    private func count(_ color: Color32, in bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 == color.argb }.count
    }

    /// A white picture with a 4×4 red square at (2, 2).
    private func picture() -> Bitmap {
        var b = Bitmap(width: 20, height: 20)
        b.fillRect(origin: p(2, 2), width: 4, height: 4, color: red)
        return b
    }

    private func select(_ from: PixelPoint, _ to: PixelPoint, in bitmap: Bitmap, fill: Color32 = .white) -> SelectionSession {
        var s = SelectionSession(mode: .rectangle, at: from, original: bitmap, fillColor: fill)
        s.drag(to: to)
        s.release()
        return s
    }

    // MARK: Rectangle selection

    func testSelectingDoesNotChangeThePicture() {
        let s = select(p(1, 1), p(8, 8), in: picture())
        XCTAssertFalse(s.isEmpty)
        XCTAssertFalse(s.isModified)
        XCTAssertEqual(s.rendered(with: ToolSettings()), picture())
        XCTAssertEqual(s.handles.count, 8)
    }

    func testClickWithoutDragSelectsNothing() {
        XCTAssertTrue(select(p(3, 3), p(3, 3), in: picture()).isEmpty)
    }

    func testMovingLiftsThePixelsAndLeavesColourTwoBehind() {
        var s = select(p(2, 2), p(5, 5), in: picture(), fill: blue)
        XCTAssertEqual(s.press(at: p(3, 3)), .handled)
        s.drag(to: p(13, 13))
        s.release()
        let moved = s.rendered(with: ToolSettings())
        XCTAssertTrue(s.isModified)
        XCTAssertEqual(moved[p(12, 12)], red)
        XCTAssertEqual(moved[p(2, 2)], blue, "the hole is Colour 2")
        XCTAssertEqual(count(red, in: moved), 16)
    }

    func testStretchingFromAHandle() {
        var s = select(p(2, 2), p(5, 5), in: picture())
        _ = s.press(at: p(5, 5))  // bottom-right handle at the outer corner (6, 6)
        s.drag(to: p(9, 9))
        s.release()
        XCTAssertEqual(count(red, in: s.rendered(with: .pixelSharp)), 64, "4×4 stretched to 8×8")
    }

    func testDeleteFillsWithColourTwo() {
        var s = select(p(2, 2), p(5, 5), in: picture(), fill: blue)
        let after = s.deleted()
        XCTAssertEqual(count(red, in: after), 0)
        XCTAssertEqual(count(blue, in: after), 16)
    }

    func testTransparentSelectionSkipsColourTwo() {
        var s = select(p(0, 0), p(7, 7), in: picture())
        _ = s.press(at: p(1, 1))
        s.drag(to: p(11, 1))
        s.release()
        var settings = ToolSettings()
        settings.background = .white
        settings.transparentSelection = true
        var underneath = picture()
        underneath.fillRect(origin: p(10, 0), width: 10, height: 20, color: blue)
        // Re-run the same move over a blue right half: white pixels must let the blue show.
        var s2 = select(p(0, 0), p(7, 7), in: underneath)
        _ = s2.press(at: p(1, 1))
        s2.drag(to: p(11, 1))
        let result = s2.rendered(with: settings)
        XCTAssertEqual(result[p(10, 0)], blue, "white in the selection is see-through")
        XCTAssertEqual(result[p(12, 2)], red)
    }

    func testSelectedPixelsAreWhatCopyAndCropUse() throws {
        let s = select(p(2, 2), p(7, 7), in: picture())
        let pixels = try XCTUnwrap(s.selectedPixels(smooth: false))
        XCTAssertEqual(pixels.width, 6)
        XCTAssertEqual(pixels[p(0, 0)], red)
        XCTAssertEqual(pixels[p(5, 5)], .white)
    }

    func testSelectAll() {
        let s = SelectionSession.all(of: picture(), fillColor: .white)
        XCTAssertEqual(s.marquee, CGRect(x: 0, y: 0, width: 20, height: 20))
        XCTAssertEqual(s.selectedPixels(smooth: false), picture())
    }

    // MARK: Free-form

    func testFreeFormOnlyTakesPixelsInsideTheOutline() throws {
        var s = SelectionSession(mode: .freeForm, at: p(0, 0), original: Bitmap(width: 20, height: 20, fill: red), fillColor: .white)
        for point in [p(19, 0), p(0, 19), p(0, 0)] { s.drag(to: point) }  // a triangle, top-left half
        s.release()
        XCTAssertEqual(s.phase, .selected)
        let pixels = try XCTUnwrap(s.selectedPixels(smooth: false))
        XCTAssertEqual(pixels[p(2, 2)], red)
        XCTAssertEqual(pixels[p(17, 17)], .white, "outside the outline comes out as Colour 2")
        let after = s.deleted()
        XCTAssertEqual(after[p(17, 17)], red, "only the outlined part is removed")
        XCTAssertEqual(after[p(2, 2)], .white)
    }

    // MARK: Paste

    func testPasteFloatsAtTheOriginAndGrowsThePicture() {
        let image = Bitmap(width: 30, height: 10, fill: red)
        let s = SelectionSession.pasting(image, at: p(0, 0), onto: Bitmap(width: 20, height: 20), fillColor: .white)
        XCTAssertTrue(s.isModified)
        let result = s.rendered(with: ToolSettings())
        XCTAssertEqual(result.width, 30, "grew to fit")
        XCTAssertEqual(result.height, 20)
        XCTAssertEqual(count(red, in: result), 300)
        XCTAssertEqual(result[p(25, 15)], .white, "new area is Colour 2")
    }

    func testPastedImageCanBeMoved() {
        var s = SelectionSession.pasting(Bitmap(width: 4, height: 4, fill: red), at: p(0, 0), onto: Bitmap(width: 20, height: 20), fillColor: .white)
        _ = s.press(at: p(1, 1))
        s.drag(to: p(11, 11))
        s.release()
        let result = s.rendered(with: ToolSettings())
        XCTAssertEqual(result[p(0, 0)], .white, "pasting leaves no hole behind")
        XCTAssertEqual(result[p(10, 10)], red)
    }

    // MARK: Transforms

    func testRotateAndFlip() {
        var b = Bitmap(width: 3, height: 2)
        b.setPixel(p(0, 0), to: red)  // top-left
        XCTAssertEqual(b.rotated(.right)[p(1, 0)], red, "top-left goes to top-right")
        XCTAssertEqual(b.rotated(.right).width, 2)
        XCTAssertEqual(b.rotated(.left)[p(0, 2)], red, "top-left goes to bottom-left")
        XCTAssertEqual(b.rotated(.halfTurn)[p(2, 1)], red)
        XCTAssertEqual(b.flipped(horizontally: true)[p(2, 0)], red)
        XCTAssertEqual(b.flipped(horizontally: false)[p(0, 1)], red)
        XCTAssertEqual(b.rotated(.right).rotated(.left), b)
    }

    func testResizeSharpAndSmooth() {
        let b = picture()
        let doubled = b.resized(width: 40, height: 40, smooth: false)
        XCTAssertEqual(count(red, in: doubled), 64)
        let smooth = b.resized(width: 10, height: 10, smooth: true)
        XCTAssertEqual(smooth.width, 10)
        XCTAssertTrue(smooth.pixels.allSatisfy { $0 >> 24 == 0xFF }, "an opaque image stays opaque")
    }

    func testSkewGrowsAndSlants() {
        let b = Bitmap(width: 10, height: 10, fill: red)
        let skewed = b.skewed(horizontal: 45, vertical: 0, smooth: false)
        XCTAssertEqual(skewed.width, 19)
        XCTAssertEqual(skewed[p(0, 0)], red, "top row stays put")
        XCTAssertEqual(skewed[p(0, 9)]?.argb, 0, "bottom row has moved right, leaving a see-through corner")
        XCTAssertEqual(skewed[p(18, 9)], red)
        let tall = b.skewed(horizontal: 0, vertical: 45, smooth: false)
        XCTAssertEqual(tall.height, 19)
        XCTAssertEqual(tall[p(0, 0)], red, "left column stays put")
        XCTAssertEqual(tall[p(9, 18)], red, "right column has moved down")
    }

    func testTransformingASelection() {
        var s = select(p(2, 2), p(5, 3), in: picture())   // 4×2
        s.transformContent(smooth: false) { $0.rotated(.right) }
        XCTAssertEqual(s.marquee, CGRect(x: 2, y: 2, width: 2, height: 4))
        XCTAssertTrue(s.isModified)
    }
}
