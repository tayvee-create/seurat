import XCTest
@testable import SeuratEngine

/// Soft-edged (partly see-through) pixels, which smooth resizing, skewing and
/// rotating leave round a selection, blend into the picture rather than turning dark.
final class CompositeTests: XCTestCase {
    /// Half-covered red, premultiplied: 50% alpha, red channel 128.
    let halfRed = Color32(argb: 0x8080_0000)

    func testStampBlendsSoftEdgesOverThePicture() {
        var picture = Bitmap(width: 1, height: 1, fill: .white)
        picture.stamp(Bitmap(width: 1, height: 1, fill: halfRed), at: PixelPoint(x: 0, y: 0))
        // Half red over white is pink, not the dark red forcing alpha to 255 gave.
        XCTAssertEqual(picture[PixelPoint(x: 0, y: 0)], Color32(red: 255, green: 127, blue: 127))
    }

    func testStampSkipsSeeThroughAndCopiesOpaque() {
        var picture = Bitmap(width: 2, height: 1, fill: .white)
        var source = Bitmap(width: 2, height: 1, fill: .black)
        source.pixels[0] = 0
        picture.stamp(source, at: PixelPoint(x: 0, y: 0))
        XCTAssertEqual(picture[PixelPoint(x: 0, y: 0)], .white)
        XCTAssertEqual(picture[PixelPoint(x: 1, y: 0)], .black)
    }

    func testStampStillSkipsTheTransparentColour() {
        var picture = Bitmap(width: 1, height: 1, fill: .black)
        picture.stamp(Bitmap(width: 1, height: 1, fill: .white), at: PixelPoint(x: 0, y: 0), transparentColor: .white)
        XCTAssertEqual(picture[PixelPoint(x: 0, y: 0)], .black)
    }

    func testFlattenedBlendsOntoTheColour() {
        var soft = Bitmap(width: 2, height: 1, fill: halfRed)
        soft.pixels[1] = 0
        let flat = soft.flattened(onto: .white)
        XCTAssertEqual(flat[PixelPoint(x: 0, y: 0)], Color32(red: 255, green: 127, blue: 127))
        XCTAssertEqual(flat[PixelPoint(x: 1, y: 0)], .white)
        XCTAssertTrue(flat.pixels.allSatisfy { $0 >> 24 == 0xFF })
    }

    func testHexRejectsSigns() {
        XCTAssertNil(Color32(hex: "+FFFFF"))
        XCTAssertEqual(Color32(hex: "#ff0000"), Color32(red: 255, green: 0, blue: 0))
    }
}
