import XCTest
@testable import SeuratEngine

final class BrushTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    /// Paints a stroke with `kind` through `points` and returns the picture.
    private func paint(_ kind: BrushKind, size: Int = 5, _ points: [PixelPoint], pressures: [Double]? = nil,
                       on start: Bitmap = Bitmap(width: 80, height: 80)) -> Bitmap {
        var bitmap = start
        var settings = ToolSettings()
        settings.foreground = red
        settings.brushKind = kind
        settings.lineWidth = size
        var stroke = Stroke(tool: .brush, button: .primary, settings: settings, at: points[0], pressure: pressures?[0] ?? 1, on: &bitmap)
        for (i, point) in points.enumerated().dropFirst() {
            stroke.move(to: point, pressure: pressures?[i] ?? 1, on: &bitmap)
        }
        return bitmap
    }

    private func painted(_ bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 != Color32.white.argb }.count
    }

    func testEveryBrushPaintsSomething() {
        for kind in BrushKind.allCases {
            let result = paint(kind, [p(10, 40), p(40, 40), p(70, 40)])
            XCTAssertGreaterThan(painted(result), 20, "\(kind) painted nothing")
            XCTAssertEqual(result[p(40, 5)], .white, "\(kind) painted far from the stroke")
            XCTAssertTrue(result.pixels.allSatisfy { $0 >> 24 == 0xFF }, "\(kind) left the picture see-through")
        }
    }

    func testMarkerIsSeeThroughAndEvenWhereTheStrokeCrossesItself() {
        // A loop that crosses itself at (40, 40).
        let result = paint(.marker, [p(20, 40), p(60, 40), p(60, 60), p(40, 60), p(40, 20)])
        let crossing = result[p(40, 40)]!, plain = result[p(25, 40)]!
        XCTAssertEqual(crossing, plain, "no darker where it overlaps")
        XCTAssertNotEqual(plain, red, "marker is see-through")
        XCTAssertGreaterThan(plain.green, 50)
    }

    func testCrayonLeavesPaperGrainShowing() {
        let result = paint(.crayon, size: 8, [p(10, 40), p(70, 40)])
        let band = (10...70).map { result[p($0, 40)]! }
        XCTAssertTrue(band.contains(.white), "some grain shows through")
        XCTAssertGreaterThan(band.filter { $0 != .white }.count, band.count / 3)
    }

    func testCalligraphyNibIsThickOneWayAndThinTheOther() {
        // Brush 1's nib runs "/", so a "\" stroke is broad and a "/" stroke is thin.
        let broad = paint(.calligraphy1, size: 8, [p(10, 10), p(70, 70)])
        let thin = paint(.calligraphy1, size: 8, [p(10, 70), p(70, 10)])
        XCTAssertGreaterThan(painted(broad), painted(thin) * 3)
    }

    func testAirbrushSpraysInsideItsCircleAndRepeatsExactly() {
        let a = paint(.airbrush, size: 3, [p(40, 40), p(41, 40)])
        let b = paint(.airbrush, size: 3, [p(40, 40), p(41, 40)])
        XCTAssertEqual(a, b, "same stroke, same spray")
        XCTAssertGreaterThan(painted(a), 10)
        let radius = BrushKind.airbrush.width(for: 3) / 2 + 2
        for y in 0..<80 {
            for x in 0..<80 where a[p(x, y)] != .white {
                XCTAssertLessThanOrEqual(hypot(Double(x - 40), Double(y - 40)), radius + 1)
            }
        }
    }

    func testLightPencilPressureMakesThinnerStrokes() {
        let heavy = paint(.brush, size: 8, [p(10, 40), p(70, 40)], pressures: [1, 1])
        let light = paint(.brush, size: 8, [p(10, 40), p(70, 40)], pressures: [0.1, 0.1])
        XCTAssertGreaterThan(painted(heavy), painted(light) * 2)
    }
}
