import CoreGraphics
import XCTest
@testable import SeuratEngine

final class BitmapTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)

    func testNewBitmapIsFilled() {
        let bitmap = Bitmap(width: 3, height: 2)
        XCTAssertEqual(bitmap.pixels.count, 6)
        XCTAssertTrue(bitmap.pixels.allSatisfy { $0 == Color32.white.argb })
    }

    func testSetPixelOutsideImageIsIgnored() {
        var bitmap = Bitmap(width: 2, height: 2)
        let before = bitmap
        bitmap.setPixel(PixelPoint(x: -1, y: 0), to: red)
        bitmap.setPixel(PixelPoint(x: 2, y: 1), to: red)
        XCTAssertEqual(bitmap, before)
        XCTAssertNil(bitmap[PixelPoint(x: 5, y: 5)])
    }

    func testDiagonalLineHitsEveryStep() {
        var bitmap = Bitmap(width: 4, height: 4)
        bitmap.drawLine(from: PixelPoint(x: 0, y: 0), to: PixelPoint(x: 3, y: 3), color: red)
        for i in 0..<4 { XCTAssertEqual(bitmap[PixelPoint(x: i, y: i)], red) }
        XCTAssertEqual(bitmap[PixelPoint(x: 1, y: 0)], .white)
    }

    func testShallowLineHasNoGapsAndIncludesEndpoints() {
        var bitmap = Bitmap(width: 10, height: 3)
        bitmap.drawLine(from: PixelPoint(x: 9, y: 2), to: PixelPoint(x: 0, y: 0), color: red)
        for x in 0..<10 {
            let column = (0..<3).filter { bitmap[PixelPoint(x: x, y: $0)] == red }
            XCTAssertEqual(column.count, 1, "column \(x)")
        }
        XCTAssertEqual(bitmap[PixelPoint(x: 0, y: 0)], red)
        XCTAssertEqual(bitmap[PixelPoint(x: 9, y: 2)], red)
    }

    func testPNGRoundTripIsLossless() throws {
        var bitmap = Bitmap(width: 5, height: 3)
        bitmap.setPixel(PixelPoint(x: 0, y: 0), to: red)
        bitmap.setPixel(PixelPoint(x: 4, y: 2), to: Color32(red: 12, green: 200, blue: 77))
        let data = try XCTUnwrap(bitmap.pngData())
        XCTAssertEqual(Bitmap(imageData: data), bitmap)
    }

    func testTransparentImageFlattensOntoWhite() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 2, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
        let bitmap = try XCTUnwrap(Bitmap(cgImage: try XCTUnwrap(context.makeImage())))
        XCTAssertEqual(bitmap[PixelPoint(x: 0, y: 0)], .white)
        XCTAssertEqual(bitmap[PixelPoint(x: 1, y: 0)], .black)
    }

    func testCanvasSizeKeepsTopLeftAndFillsNewArea() {
        var bitmap = Bitmap(width: 4, height: 3)
        bitmap.setPixel(PixelPoint(x: 0, y: 0), to: .black)
        bitmap.setPixel(PixelPoint(x: 3, y: 2), to: .black)

        let grown = bitmap.withCanvasSize(width: 6, height: 5, fill: Color32(red: 255, green: 0, blue: 0))
        XCTAssertEqual(grown.width, 6)
        XCTAssertEqual(grown.height, 5)
        XCTAssertEqual(grown[PixelPoint(x: 0, y: 0)], .black)
        XCTAssertEqual(grown[PixelPoint(x: 3, y: 2)], .black)
        XCTAssertEqual(grown[PixelPoint(x: 1, y: 1)], .white)
        XCTAssertEqual(grown[PixelPoint(x: 5, y: 4)], Color32(red: 255, green: 0, blue: 0))
        XCTAssertEqual(grown[PixelPoint(x: 4, y: 0)], Color32(red: 255, green: 0, blue: 0))

        let shrunk = bitmap.withCanvasSize(width: 2, height: 2, fill: .white)
        XCTAssertEqual(shrunk.width, 2)
        XCTAssertEqual(shrunk[PixelPoint(x: 0, y: 0)], .black)
    }
}
