import XCTest
@testable import SeuratEngine

final class FreeRotateTests: XCTestCase {
    private func pattern(width: Int, height: Int) -> Bitmap {
        var bitmap = Bitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width {
                bitmap.setPixel(PixelPoint(x: x, y: y), to: Color32(red: UInt8(x * 9 % 256), green: UInt8(y * 5 % 256), blue: 40))
            }
        }
        return bitmap
    }

    func testQuarterTurnsAreExact() {
        let image = pattern(width: 7, height: 4)
        XCTAssertEqual(image.rotated(byDegrees: 90, smooth: true), image.rotated(.right))
        XCTAssertEqual(image.rotated(byDegrees: -90, smooth: true), image.rotated(.left))
        XCTAssertEqual(image.rotated(byDegrees: 180, smooth: false), image.rotated(.halfTurn))
        XCTAssertEqual(image.rotated(byDegrees: 360, smooth: false), image)
    }

    func testGrowsToFitWithSeeThroughCorners() {
        let image = Bitmap(width: 100, height: 50, fill: Color32(red: 255, green: 0, blue: 0))
        let turned = image.rotated(byDegrees: 30, smooth: true)
        // 100 cos 30 + 50 sin 30 = 111.6; 100 sin 30 + 50 cos 30 = 93.3
        XCTAssertEqual(turned.width, 112)
        XCTAssertEqual(turned.height, 94)
        XCTAssertEqual(turned.pixels[0] >> 24, 0, "top-left corner is uncovered")
        XCTAssertEqual(turned.pixels[47 * 112 + 56], 0xFFFF_0000, "the middle is the picture")
    }

    func testTrimmedHasNoCornersAndKeepsShape() {
        let image = Bitmap(width: 400, height: 300, fill: Color32(red: 0, green: 0, blue: 255))
        for degrees in [-12.5, 3.0, 20.0, 45.0] {
            let trimmed = image.rotated(byDegrees: degrees, smooth: true, trimmed: true)
            XCTAssertTrue(trimmed.pixels.allSatisfy { $0 == 0xFF00_00FF }, "\(degrees)°: no see-through or blended pixels")
            XCTAssertEqual(Double(trimmed.width) / Double(trimmed.height), 4.0 / 3.0, accuracy: 0.03)
            let size = Bitmap.rotatedSize(width: 400, height: 300, degrees: degrees, trimmed: true)
            XCTAssertEqual(size.width, trimmed.width)
            XCTAssertEqual(size.height, trimmed.height)
        }
    }

    func testClockwise() {
        // A dot right of centre goes below centre when turned clockwise.
        var image = Bitmap(width: 41, height: 41, fill: Color32(red: 255, green: 255, blue: 255))
        image.setPixel(PixelPoint(x: 35, y: 20), to: Color32(red: 0, green: 0, blue: 0))
        let turned = image.rotated(byDegrees: 89, smooth: false)
        let darkest = turned.pixels.firstIndex(of: 0xFF00_0000)!
        let x = darkest % turned.width, y = darkest / turned.width
        XCTAssertEqual(Double(x), Double(turned.width) / 2, accuracy: 2)
        XCTAssertGreaterThan(y, turned.height / 2 + 10)
    }
}
