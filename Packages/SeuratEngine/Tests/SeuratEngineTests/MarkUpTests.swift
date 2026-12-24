import CoreGraphics
import XCTest
@testable import SeuratEngine

/// The tools for marking up screenshots: hiding, numbered steps and speech bubbles.
final class MarkUpTests: XCTestCase {
    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }
    private let red = Color32(red: 255, green: 0, blue: 0)

    // MARK: Hiding

    /// Black and white columns, one pixel each: detail that hiding must destroy.
    private var stripes: Bitmap {
        var bitmap = Bitmap(width: 60, height: 40)
        for i in bitmap.pixels.indices where (i % 60).isMultiple(of: 2) { bitmap.pixels[i] = Color32.black.argb }
        return bitmap
    }

    func testPixelateMakesOneColourSquares() {
        let hidden = stripes.pixelated(blockSize: 12)
        for y in 0..<40 {
            for x in 0..<60 {
                XCTAssertEqual(hidden[p(x, y)], hidden[p(x / 12 * 12, y / 12 * 12)])
            }
        }
        XCTAssertEqual(Int(hidden[p(0, 0)]!.red), 128, accuracy: 1, "half black, half white")
    }

    func testBlurWipesOutFineDetailAndKeepsAFlatColour() {
        let hidden = stripes.blurred(radius: 8)
        for x in 10..<50 {
            XCTAssertEqual(Int(hidden[p(x, 20)]!.green), 128, accuracy: 6)
        }
        let flat = Bitmap(width: 30, height: 30, fill: red)
        XCTAssertEqual(flat.blurred(radius: 9), flat)
        XCTAssertEqual(flat.pixelated(blockSize: 7), flat)
    }

    func testHidingKeepsSeeThroughPixelsAndDoesNotBleedThem() {
        // Red on the left, see-through on the right, as a free-form selection has.
        var selection = Bitmap(width: 40, height: 40, fill: red)
        for i in selection.pixels.indices where i % 40 >= 20 { selection.pixels[i] = 0 }
        for hiding in [Bitmap.Hiding.blur, .pixelate, .blackOut] {
            let hidden = selection.hidden(by: hiding)
            let expected = hiding == .blackOut ? Color32.black : red
            for i in hidden.pixels.indices {
                XCTAssertEqual(hidden.pixels[i], i % 40 >= 20 ? 0 : expected.argb, "\(hiding)")
            }
        }
    }

    func testBlackOutLeavesNothing() {
        XCTAssertEqual(stripes.hidden(by: .blackOut), Bitmap(width: 60, height: 40, fill: .black))
    }

    func testHidingASinglePixelWideSelection() {
        for hiding in [Bitmap.Hiding.blur, .pixelate, .blackOut] {
            let hidden = Bitmap(width: 1, height: 30, fill: .black).hidden(by: hiding)
            XCTAssertEqual(hidden, Bitmap(width: 1, height: 30, fill: .black))
        }
    }

    // MARK: Numbered steps

    private func step(_ number: Int, at point: PixelPoint, on bitmap: inout Bitmap) -> Stroke {
        var settings = ToolSettings()
        settings.foreground = red
        settings.stepNumber = number
        return Stroke(tool: .step, button: .primary, settings: settings, at: point, on: &bitmap)
    }

    func testStepDrawsAColouredDiscWithItsNumber() {
        for number in [1, 10, 999] {
            var bitmap = Bitmap(width: 80, height: 80, fill: Color32(red: 0, green: 0, blue: 200))
            _ = step(number, at: p(40, 40), on: &bitmap)
            XCTAssertEqual(bitmap[p(40, 24)], red, "the disc, above the number")
            XCTAssertGreaterThan(bitmap.pixels.filter { $0 == Color32.white.argb }.count, 60, "the number and ring")
            XCTAssertEqual(bitmap[p(10, 10)], Color32(red: 0, green: 0, blue: 200))
        }
    }

    func testStepNumberIsCentred() {
        var bitmap = Bitmap(width: 80, height: 80, fill: red)
        bitmap.drawStep(8, at: p(40, 40), diameter: 64, color: red, smooth: false)
        // White inside the ring is the figure.
        var xs: [Int] = [], ys: [Int] = []
        for y in 14...66 {
            for x in 14...66 where hypot(Double(x - 40), Double(y - 40)) < 28 && bitmap[p(x, y)] == .white {
                xs.append(x); ys.append(y)
            }
        }
        XCTAssertEqual(Double(xs.min()! + xs.max()!) / 2, 40, accuracy: 1)
        XCTAssertEqual(Double(ys.min()! + ys.max()!) / 2, 40, accuracy: 1)
    }

    func testDraggingAStepMovesItAndReportsWhatChanged() {
        let blank = Bitmap(width: 200, height: 120)
        var moved = blank
        var stroke = step(3, at: p(30, 30), on: &moved)
        for point in [p(50, 40), p(150, 80), p(198, 118)] {
            let before = moved
            stroke.move(to: point, on: &moved)
            let changed = stroke.lastChange!
            for i in moved.pixels.indices where moved.pixels[i] != before.pixels[i] {
                XCTAssertTrue(changed.edges.contains(p(i % 200, i / 200).centre), "changed outside lastChange")
            }
        }
        var direct = blank
        _ = step(3, at: p(198, 118), on: &direct)
        XCTAssertEqual(moved, direct, "nothing left behind where it was dragged from")
    }

    func testLightStepsHaveBlackNumbers() {
        XCTAssertFalse(Color32(red: 255, green: 220, blue: 0).prefersWhiteText)
        XCTAssertTrue(red.prefersWhiteText)
    }

    // MARK: Shapes

    func testNewShapesFillTheirBox() {
        let box = CGRect(x: 10, y: 20, width: 100, height: 60)
        for kind in [ShapeKind.fourPointStar, .fivePointStar, .sixPointStar, .roundedCallout, .ovalCallout, .heart, .lightning] {
            let bounds = kind.path(in: box)!.boundingBoxOfPath
            XCTAssertEqual(bounds.minX, box.minX, accuracy: 0.5, "\(kind)")
            XCTAssertEqual(bounds.maxX, box.maxX, accuracy: 0.5, "\(kind)")
            XCTAssertEqual(bounds.minY, box.minY, accuracy: 0.5, "\(kind)")
            XCTAssertEqual(bounds.maxY, box.maxY, accuracy: 0.5, "\(kind)")
        }
    }

    /// Which corner of the box the tail is nearest, from the ink in the outer rows.
    private func tail(_ bitmap: Bitmap) -> String {
        let ink = bitmap.pixels.indices.filter { bitmap.pixels[$0] != Color32.white.argb }
        let rows = ink.map { $0 / bitmap.width }
        let top = ink.filter { $0 / bitmap.width == rows.min()! }, bottom = ink.filter { $0 / bitmap.width == rows.max()! }
        let (name, row) = top.count < bottom.count ? ("top", top) : ("bottom", bottom)
        return name + (row[0] % bitmap.width < bitmap.width / 2 ? " left" : " right")
    }

    func testSpeechBubbleTailFollowsTheDrag() {
        var settings = ToolSettings.pixelSharp
        settings.shapeFill = true
        for smooth in [false, true] {
            settings.smoothEdges = smooth
            for (from, to, expected) in [(p(5, 5), p(94, 94), "bottom left"), (p(94, 5), p(5, 94), "bottom right"),
                                         (p(5, 94), p(94, 5), "top left"), (p(94, 94), p(5, 5), "top right")] {
                var bitmap = Bitmap(width: 100, height: 100)
                bitmap.dragShape(.roundedCallout, from, to, settings: settings)
                XCTAssertEqual(tail(bitmap), expected, "smooth=\(smooth)")
            }
        }
    }

    func testResizingKeepsTheTailWhereItIs() {
        var bitmap = Bitmap(width: 100, height: 100)
        var session = bitmap.dragShape(.roundedCallout, p(60, 10), p(10, 60), settings: .pixelSharp)
        XCTAssertEqual(tail(bitmap), "bottom right")
        _ = session.press(at: p(60, 60))
        session.drag(to: p(90, 90))
        session.release()
        XCTAssertEqual(session.shape.bounds, CGRect(x: 10, y: 10, width: 81, height: 81))
        XCTAssertEqual(tail(session.rendered(with: .pixelSharp)), "bottom right")
    }
}
