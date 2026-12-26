import XCTest
@testable import SeuratEngine

/// The Clone tool: painting with another part of the picture.
final class CloneTests: XCTestCase {
    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    /// Every pixel a different colour, so a copy can be traced to where it came from.
    private var chart: Bitmap {
        var bitmap = Bitmap(width: 200, height: 120)
        for y in 0..<120 { for x in 0..<200 { bitmap.pixels[y * 200 + x] = 0xFF00_0000 | UInt32(x) << 16 | UInt32(y) << 8 } }
        return bitmap
    }

    private func settings(size: Int, smooth: Bool) -> ToolSettings {
        var settings = ToolSettings()
        settings.cloneSize = size
        settings.smoothEdges = smooth
        return settings
    }

    func testPaintsWithWhatIsAtTheOffset() {
        let before = chart
        var bitmap = before
        var stroke = Stroke(tool: .clone, button: .primary, settings: settings(size: 20, smooth: false), at: p(120, 60),
                            cloneOffset: p(-80, -20), on: &bitmap)
        stroke.move(to: p(150, 60), on: &bitmap)
        for x in 112...158 { XCTAssertEqual(bitmap[p(x, 60)], before[p(x - 80, 40)]) }
        XCTAssertEqual(bitmap[p(150, 75)], before[p(150, 75)], "outside the brush")
        XCTAssertEqual(bitmap[p(40, 40)], before[p(40, 40)], "the source is left alone")
    }

    func testBrushingOverTheSourceDoesNotRepeatTheCopy() {
        let before = chart
        var bitmap = before
        var stroke = Stroke(tool: .clone, button: .primary, settings: settings(size: 10, smooth: false), at: p(60, 60),
                            cloneOffset: p(15, 0), on: &bitmap)
        for x in stride(from: 61, through: 140, by: 1) { stroke.move(to: p(x, 60), on: &bitmap) }
        for x in 60...140 { XCTAssertEqual(bitmap[p(x, 60)], before[p(x + 15, 60)]) }
    }

    func testSoftEdgeFadesAndDoesNotBuildUp() {
        var bitmap = Bitmap(width: 200, height: 100)            // white, with black on the right
        for y in 0..<100 { for x in 100..<200 { bitmap.pixels[y * 200 + x] = Color32.black.argb } }
        var stroke = Stroke(tool: .clone, button: .primary, settings: settings(size: 40, smooth: true), at: p(50, 50),
                            cloneOffset: p(100, 0), on: &bitmap)
        let once = bitmap
        XCTAssertEqual(once[p(50, 50)], .black)
        let edge = Int(once[p(66, 50)]!.red)
        XCTAssertTrue((60...200).contains(edge), "part way: \(edge)")
        for _ in 0..<10 { stroke.move(to: p(50, 50), on: &bitmap) }
        XCTAssertEqual(bitmap, once)
    }

    func testNothingIsPaintedFromOffThePicture() {
        let before = chart
        var bitmap = before
        var stroke = Stroke(tool: .clone, button: .primary, settings: settings(size: 30, smooth: false), at: p(100, 60),
                            cloneOffset: p(-100, -60), on: &bitmap)
        XCTAssertEqual(bitmap[p(100, 60)], before[p(0, 0)])
        XCTAssertEqual(bitmap[p(95, 60)], before[p(95, 60)])
        stroke.move(to: p(-40, -40), on: &bitmap)
        stroke.move(to: p(400, 300), on: &bitmap)
        var away = before
        _ = Stroke(tool: .clone, button: .primary, settings: settings(size: 30, smooth: true), at: p(50, 50),
                   cloneOffset: p(5000, 5000), on: &away)
        XCTAssertEqual(away, before)
    }

    func testReportsEverythingItChanged() {
        let before = chart
        var bitmap = before
        var stroke = Stroke(tool: .clone, button: .primary, settings: settings(size: 40, smooth: true), at: p(60, 60),
                            cloneOffset: p(50, 10), on: &bitmap)
        var seen = stroke.lastChange!
        stroke.move(to: p(100, 70), on: &bitmap)
        seen = seen.union(stroke.lastChange!)
        for i in bitmap.pixels.indices where bitmap.pixels[i] != before.pixels[i] {
            let x = i % 200, y = i / 200
            XCTAssertTrue(x >= seen.minX && x <= seen.maxX && y >= seen.minY && y <= seen.maxY)
        }
    }
}
