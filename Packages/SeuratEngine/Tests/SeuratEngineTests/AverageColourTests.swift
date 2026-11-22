import XCTest
@testable import SeuratEngine

final class AverageColourTests: XCTestCase {
    func testSolidColourAveragesToItself() {
        let teal = Color32(red: 46, green: 111, blue: 115)
        let bitmap = Bitmap(width: 5, height: 4, fill: teal)
        XCTAssertEqual(AverageColour.average(of: bitmap), teal)
        XCTAssertEqual(AverageColour.mostCommon(in: bitmap)?.color, teal)
        XCTAssertEqual(AverageColour.mostCommon(in: bitmap)?.share ?? 0, 1, accuracy: 1e-9)
    }

    func testBlackAndWhiteMixLightCorrectly() {
        // Half black, half white is mid-grey light: #BCBCBC, not the #808080
        // that averaging the numbers gives.
        var bitmap = Bitmap(width: 2, height: 1, fill: .white)
        bitmap.setPixel(PixelPoint(x: 0, y: 0), to: Color32(red: 0, green: 0, blue: 0))
        let average = AverageColour.average(of: bitmap)
        XCTAssertEqual(average, Color32(red: 188, green: 188, blue: 188))
    }

    func testMostCommonPicksTheBiggestArea() {
        let red = Color32(red: 215, green: 38, blue: 61)
        var bitmap = Bitmap(width: 10, height: 1, fill: .white)
        for x in 0..<7 { bitmap.setPixel(PixelPoint(x: x, y: 0), to: red) }
        let result = AverageColour.mostCommon(in: bitmap)
        XCTAssertEqual(result?.color, red)
        XCTAssertEqual(result?.share ?? 0, 0.7, accuracy: 1e-9)
    }

    func testSeeThroughPixelsAreIgnored() {
        let blue = Color32(red: 20, green: 60, blue: 200)
        var bitmap = Bitmap(width: 4, height: 1, fill: blue)
        bitmap.setPixel(PixelPoint(x: 3, y: 0), to: Color32(argb: 0x00FF_FFFF))
        XCTAssertEqual(AverageColour.average(of: bitmap), blue)
        XCTAssertEqual(AverageColour.mostCommon(in: bitmap)?.share ?? 0, 1, accuracy: 1e-9)
    }

    func testNothingToAverage() {
        let bitmap = Bitmap(width: 2, height: 2, fill: Color32(argb: 0))
        XCTAssertNil(AverageColour.average(of: bitmap))
        XCTAssertNil(AverageColour.mostCommon(in: bitmap))
    }

    func testMedianIgnoresSpecks() {
        // Mostly one blue with a few white specks: the median stays the blue, while
        // the average is pulled paler.
        let blue = Color32(red: 30, green: 80, blue: 160)
        var bitmap = Bitmap(width: 10, height: 1, fill: blue)
        for x in 0..<3 { bitmap.setPixel(PixelPoint(x: x, y: 0), to: .white) }
        XCTAssertEqual(AverageColour.median(of: bitmap), blue)
        XCTAssertNotEqual(AverageColour.average(of: bitmap), blue)
    }

    func testMedianTakesEachChannelsMiddle() {
        var bitmap = Bitmap(width: 3, height: 1)
        bitmap.setPixel(PixelPoint(x: 0, y: 0), to: Color32(red: 10, green: 200, blue: 50))
        bitmap.setPixel(PixelPoint(x: 1, y: 0), to: Color32(red: 20, green: 100, blue: 250))
        bitmap.setPixel(PixelPoint(x: 2, y: 0), to: Color32(red: 30, green: 150, blue: 0))
        XCTAssertEqual(AverageColour.median(of: bitmap), Color32(red: 20, green: 150, blue: 50))
        XCTAssertNil(AverageColour.median(of: Bitmap(width: 1, height: 1, fill: Color32(argb: 0))))
    }
}
