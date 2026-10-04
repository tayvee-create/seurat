import XCTest
@testable import SeuratEngine

final class TextTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)
    let blue = Color32(red: 0, green: 0, blue: 255)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    private func count(_ color: Color32, in bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 == color.argb }.count
    }

    private let box = PixelRect(PixelPoint(x: 10, y: 10), PixelPoint(x: 109, y: 49))

    func testTextIsDrawnInColourOneInsideTheBox() {
        var bitmap = Bitmap(width: 140, height: 80)
        bitmap.drawText("Hello", in: box, style: TextStyle(size: 24), color: red, background: nil, smooth: false)
        XCTAssertGreaterThan(count(red, in: bitmap), 50)
        for y in 0..<80 {
            for x in 0..<140 where x < 10 || x > 109 || y < 10 || y > 49 {
                XCTAssertEqual(bitmap[p(x, y)], .white, "\(x),\(y) is outside the box")
            }
        }
    }

    func testTextStartsAtTheTopOfTheBox() {
        var bitmap = Bitmap(width: 140, height: 80)
        bitmap.drawText("H", in: box, style: TextStyle(size: 24), color: red, background: nil, smooth: false)
        let rows = (0..<80).filter { y in (0..<140).contains { bitmap[p($0, y)] == red } }
        XCTAssertLessThan(rows.min()!, 25, "the H sits near the top, not the bottom")
    }

    func testPixelSharpTextUsesOnlyTwoColours() {
        var bitmap = Bitmap(width: 140, height: 80)
        bitmap.drawText("Sharp", in: box, style: TextStyle(size: 20), color: red, background: nil, smooth: false)
        XCTAssertEqual(Set(bitmap.pixels).count, 2)
        var smooth = Bitmap(width: 140, height: 80)
        smooth.drawText("Smooth", in: box, style: TextStyle(size: 20), color: red, background: nil, smooth: true)
        XCTAssertGreaterThan(Set(smooth.pixels).count, 2)
    }

    func testOpaqueBackgroundFillsTheBox() {
        var bitmap = Bitmap(width: 140, height: 80)
        bitmap.drawText("Hi", in: box, style: TextStyle(size: 20), color: red, background: blue, smooth: false)
        XCTAssertEqual(bitmap[p(105, 45)], blue)
        XCTAssertEqual(bitmap[p(5, 5)], .white)
    }

    func testHeightGrowsWithLines() {
        let style = TextStyle(size: 20)
        let one = style.height(of: "One", width: 200)
        let three = style.height(of: "One\nTwo\nThree", width: 200)
        XCTAssertGreaterThan(three, one * 2)
        XCTAssertGreaterThan(style.height(of: "a long line that has to wrap round", width: 60), one)
    }

    func testStrikethroughAddsALine() {
        var plain = Bitmap(width: 140, height: 80), struck = plain
        var style = TextStyle(size: 24)
        plain.drawText("oooo", in: box, style: style, color: red, background: nil, smooth: false)
        style.strikethrough = true
        struck.drawText("oooo", in: box, style: style, color: red, background: nil, smooth: false)
        XCTAssertGreaterThan(count(red, in: struck), count(red, in: plain))
    }
}
