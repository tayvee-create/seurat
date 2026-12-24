import XCTest
@testable import SeuratEngine

/// Erase Object: marking what to erase, and putting the filled pieces back.
final class ObjectEraseTests: XCTestCase {
    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }
    private let red = Color32(red: 255, green: 0, blue: 0)
    private let blue = Color32(red: 0, green: 0, blue: 255)

    /// Stands in for the model: fills with the average of what's known.
    private func averageFill(_ picture: Bitmap, _ known: [UInt8]) -> Bitmap {
        var r = 0, g = 0, b = 0, n = 0
        for i in known.indices where known[i] == 1 {
            r += Int(picture.pixels[i] >> 16 & 0xFF); g += Int(picture.pixels[i] >> 8 & 0xFF); b += Int(picture.pixels[i] & 0xFF); n += 1
        }
        return Bitmap(width: 512, height: 512, fill: Color32(red: UInt8(r / n), green: UInt8(g / n), blue: UInt8(b / n)))
    }

    private func picture(_ width: Int, _ height: Int, redAt squares: [PixelRect]) -> (Bitmap, ObjectMarks) {
        var bitmap = Bitmap(width: width, height: height, fill: blue), marks = ObjectMarks(width: width, height: height)
        for square in squares {
            let object = Bitmap(width: square.width, height: square.height, fill: red)
            bitmap.stamp(object, at: p(square.minX, square.minY))
            marks.add(object, at: p(square.minX, square.minY))
        }
        return (bitmap, marks)
    }

    // MARK: Marks

    func testBrushMarksARoundSweepAndItsBounds() {
        var marks = ObjectMarks(width: 100, height: 60)
        XCTAssertTrue(marks.isEmpty)
        marks.paint(from: p(20, 30), to: p(60, 30), size: 11)
        XCTAssertTrue(marks[p(40, 30)])
        XCTAssertTrue(marks[p(40, 35)])
        XCTAssertFalse(marks[p(40, 37)])
        XCTAssertFalse(marks[p(15, 25)], "round ends")
        marks.paint(from: p(0, 30), to: p(99, 30), size: 60, marking: false)
        XCTAssertTrue(marks.isEmpty)
    }

    func testBrushingOffTheEdgeIsClipped() {
        var marks = ObjectMarks(width: 30, height: 30)
        marks.paint(from: p(-20, -20), to: p(5, 5), size: 8)
        XCTAssertTrue(marks[p(0, 0)])
        XCTAssertEqual(marks.bounds?.minX, 0)
        var none = ObjectMarks(width: 30, height: 30)
        none.paint(from: p(-50, -50), to: p(-40, -40), size: 8)
        XCTAssertTrue(none.isEmpty)
        none.add(Bitmap(width: 5, height: 5, fill: red), at: p(40, 40))
        none.add(Bitmap(width: 5, height: 5, fill: red), at: p(-9, -9))
        XCTAssertTrue(none.isEmpty)
    }

    func testRemovingAMarkLeavesTheOthers() {
        var marks = ObjectMarks(width: 100, height: 40)
        marks.paint(from: p(20, 20), to: p(20, 20), size: 10)
        marks.paint(from: p(70, 20), to: p(70, 20), size: 10)
        marks.removeMark(at: p(50, 20))
        XCTAssertTrue(marks[p(20, 20)], "nothing there to remove")
        marks.removeMark(at: p(20, 20))
        XCTAssertFalse(marks[p(22, 21)])
        XCTAssertTrue(marks[p(70, 20)])
        XCTAssertGreaterThan(marks.bounds!.minX, 60)
    }

    func testMarksFollowASelectionsShapeAndAFoundObject() {
        var area = Bitmap.transparent(width: 10, height: 10)
        area.pixels[0] = red.argb
        var marks = ObjectMarks(width: 20, height: 20)
        marks.add(area, at: p(4, 5))
        XCTAssertEqual(marks.bounds, PixelRect(p(4, 5), p(4, 5)))
        var found = [UInt8](repeating: 100, count: 400)
        found[0] = 128
        marks.add(found: found)
        XCTAssertEqual(marks.bounds, PixelRect(p(0, 0), p(4, 5)))
    }

    func testHighlightCoversTheMarksAndStaysSmall() {
        var marks = ObjectMarks(width: 4000, height: 100)
        marks.add(Bitmap(width: 3000, height: 50, fill: red), at: p(10, 10))
        let wash = marks.highlight(red, opacity: 0.5, maximumSide: 1000)!
        XCTAssertEqual(wash.width, 1000)
        XCTAssertEqual(wash.pixels[0] >> 24, 128)
        XCTAssertNil(ObjectMarks(width: 5, height: 5).highlight(red, opacity: 0.5))
    }

    // MARK: Filling

    func testErasingLeavesNoTraceAndNothingElseChanges() throws {
        for size in [(120, 90), (700, 600), (1600, 1100)] {
            let square = PixelRect(origin: p(size.0 / 2, size.1 / 3), width: size.0 / 5, height: size.0 / 6)
            var (bitmap, marks) = picture(size.0, size.1, redAt: [square])
            bitmap.pixels[size.0 + 1] = Color32.black.argb
            let erased = try ObjectFill.erase(marks, from: bitmap, fill: averageFill)
            XCTAssertEqual(erased[p(1, 1)], .black)
            for i in erased.pixels.indices where i != size.0 + 1 {
                XCTAssertEqual(Int(erased.pixels[i] & 0xFF), 255, accuracy: 3)
                if erased.pixels[i] >> 24 != 255 { return XCTFail("see-through pixel") }
            }
        }
    }

    func testAnObjectInTheCornerIsErasedCleanly() throws {
        for (width, height) in [(200, 150), (1800, 1400)] {
            let corner = PixelRect(origin: p(0, 0), width: width / 2, height: height / 2)
            let (bitmap, marks) = picture(width, height, redAt: [corner])
            XCTAssertEqual(try ObjectFill.erase(marks, from: bitmap, fill: averageFill), Bitmap(width: width, height: height, fill: blue))
        }
    }

    func testObjectsFarApartAreFilledSeparatelyAtFullSharpness() throws {
        let squares = [PixelRect(origin: p(50, 50), width: 40, height: 40), PixelRect(origin: p(2800, 1900), width: 40, height: 40)]
        let (bitmap, marks) = picture(3000, 2000, redAt: squares)
        XCTAssertEqual(ObjectFill.Objects(marks).boxes, squares)
        var calls = 0, sharpened = 0, heard: [Double] = []
        let erased = try ObjectFill.erase(marks, from: bitmap, progress: { heard.append($0) }, sharpen: { sharpened += 1; return $0 }) {
            calls += 1
            XCTAssertEqual($0.width, 512)
            return self.averageFill($0, $1)
        }
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(sharpened, 0, "small objects are filled at the photo's own size")
        XCTAssertEqual(heard, [0.5, 1])
        XCTAssertEqual(erased, Bitmap(width: 3000, height: 2000, fill: blue))
    }

    func testTheModelNeverSeesAnyOfTheObjects() throws {
        // Two objects in the same view: filling one mustn't copy the other.
        let squares = [PixelRect(origin: p(100, 100), width: 60, height: 60), PixelRect(origin: p(260, 100), width: 60, height: 60)]
        let (bitmap, marks) = picture(500, 300, redAt: squares)
        _ = try ObjectFill.erase(marks, from: bitmap) { small, known in
            XCTAssertFalse(known.indices.contains { known[$0] == 1 && small.pixels[$0] != self.blue.argb })
            return self.averageFill(small, known)
        }
    }

    func testABigObjectsFillIsSharpened() throws {
        let (bitmap, marks) = picture(2000, 1500, redAt: [PixelRect(origin: p(500, 300), width: 800, height: 800)])
        var sharpened = 0
        _ = try ObjectFill.erase(marks, from: bitmap, sharpen: {
            sharpened += 1
            return $0.resized(width: 2048, height: 2048, smooth: true)
        }, fill: averageFill)
        XCTAssertEqual(sharpened, 1)
    }

    func testTheFillMatchesThePhotosGrain() throws {
        // Speckled grey: a smooth fill would show as a flat patch.
        var bitmap = Bitmap(width: 900, height: 700), marks = ObjectMarks(width: 900, height: 700), seed: UInt32 = 1
        for i in bitmap.pixels.indices {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let v = 108 + (seed >> 24) % 41
            bitmap.pixels[i] = 0xFF00_0000 | v << 16 | v << 8 | v
        }
        marks.add(Bitmap(width: 200, height: 200, fill: red), at: p(300, 250))
        let erased = try ObjectFill.erase(marks, from: bitmap, fill: averageFill)
        func spread(_ of: Bitmap) -> Double {
            let values = (270..<430).flatMap { y in (320..<480).map { Double(of.pixels[y * 900 + $0] & 0xFF) } }
            let mean = values.reduce(0, +) / Double(values.count)
            return (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
        }
        XCTAssertEqual(spread(erased), spread(bitmap), accuracy: spread(bitmap) * 0.15)
        XCTAssertNotEqual(erased, bitmap)
    }

    func testErasingEverythingIsRefused() {
        let (bitmap, marks) = picture(80, 60, redAt: [PixelRect(origin: p(0, 0), width: 80, height: 60)])
        XCTAssertThrowsError(try ObjectFill.erase(marks, from: bitmap, fill: averageFill))
    }
}
