import XCTest
@testable import SeuratEngine

final class ShapeSessionTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    private func count(_ color: Color32, in bitmap: Bitmap) -> Int {
        bitmap.pixels.filter { $0 == color.argb }.count
    }

    // MARK: Drawing and editing

    func testBoxShapeBecomesEditableWithEightHandles() {
        var bitmap = Bitmap(width: 40, height: 40)
        let session = bitmap.dragShape(.rectangle, p(5, 5), p(14, 9), settings: .pixelSharp)
        XCTAssertEqual(session.phase, .editing)
        XCTAssertEqual(session.selectionBox, CGRect(x: 5, y: 5, width: 10, height: 5))
        XCTAssertEqual(session.handles.count, 8)
        XCTAssertEqual(session.handles[4], CGPoint(x: 15, y: 10), "bottom-right handle sits on the outer corner")
    }

    func testClickWithoutDragIsEmpty() {
        var bitmap = Bitmap(width: 10, height: 10)
        XCTAssertTrue(bitmap.dragShape(.ellipse, p(3, 3), settings: .pixelSharp).isEmpty)
    }

    func testMovingAShapeRedrawsItFromTheOriginal() {
        var bitmap = Bitmap(width: 40, height: 40)
        var session = bitmap.dragShape(.rectangle, p(5, 5), p(14, 14), settings: .pixelSharp)
        XCTAssertEqual(session.press(at: p(10, 10)), .handled)
        session.drag(to: p(25, 20))
        session.release()
        let moved = session.rendered(with: .pixelSharp)
        XCTAssertEqual(moved[p(5, 5)], .white, "nothing left behind at the old position")
        XCTAssertEqual(moved[p(20, 15)], .black)
        XCTAssertEqual(session.selectionBox, CGRect(x: 20, y: 15, width: 10, height: 10))
    }

    func testResizingFromTheCornerHandle() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.rectangle, p(10, 10), p(19, 19), settings: .pixelSharp)
        XCTAssertEqual(session.press(at: p(19, 19)), .handled, "the bottom-right handle")
        session.drag(to: p(39, 29))
        session.release()
        XCTAssertEqual(session.selectionBox, CGRect(x: 10, y: 10, width: 30, height: 20))
    }

    func testResizingPastTheOppositeEdgeFlips() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.rectangle, p(20, 20), p(29, 29), settings: .pixelSharp)
        _ = session.press(at: p(29, 25))  // right-edge handle
        session.drag(to: p(10, 25))
        // Columns 10 to 20: the anchored left column stays in the box.
        XCTAssertEqual(session.selectionBox?.minX, 10)
        XCTAssertEqual(session.selectionBox?.maxX, 21)
    }

    func testPressOutsideTheShapeAsksToCommit() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.ellipse, p(10, 10), p(19, 19), settings: .pixelSharp)
        XCTAssertEqual(session.press(at: p(50, 50)), .outside)
    }

    func testRestylingAnEditedShape() {
        var bitmap = Bitmap(width: 30, height: 30)
        let session = bitmap.dragShape(.rectangle, p(2, 2), p(20, 20), settings: .pixelSharp)
        var settings = ToolSettings.pixelSharp
        settings.foreground = red
        settings.lineWidth = 3
        let restyled = session.rendered(with: settings)
        XCTAssertEqual(restyled[p(4, 10)], red, "thicker and red")
        XCTAssertEqual(count(.black, in: restyled), 0)
    }

    func testLineHasEndHandlesThatMoveTheEnds() {
        var bitmap = Bitmap(width: 40, height: 40)
        var session = bitmap.dragShape(.line, p(5, 5), p(30, 5), settings: .pixelSharp)
        XCTAssertNil(session.selectionBox)
        XCTAssertEqual(session.handles, [p(5, 5).centre, p(30, 5).centre])
        _ = session.press(at: p(30, 5))
        session.drag(to: p(30, 30))
        session.release()
        XCTAssertEqual(session.shape.geometry, .line(p(5, 5), p(30, 30)))
    }

    // MARK: Curve and polygon

    func testCurveTakesTwoBendsBeforeEditing() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.curve, p(5, 50), p(55, 50), settings: .pixelSharp)
        XCTAssertEqual(session.phase, .bending(0))
        _ = session.press(at: p(30, 10))
        session.release()
        XCTAssertEqual(session.phase, .bending(1))
        _ = session.press(at: p(45, 5))
        session.release()
        XCTAssertEqual(session.phase, .editing)
        let drawn = session.rendered(with: .pixelSharp)
        XCTAssertEqual(drawn[p(30, 50)], .white, "the curve has been pulled away from the straight line")
        XCTAssertGreaterThan(count(.black, in: drawn), 50)
    }

    func testCurveSelectionBoxFitsTheCurveNotItsControlPoints() {
        var bitmap = Bitmap(width: 100, height: 100)
        var session = bitmap.dragShape(.curve, p(10, 50), p(90, 50), settings: .pixelSharp)
        _ = session.press(at: p(50, 0))
        session.release()
        _ = session.press(at: p(50, 0))
        session.release()
        let box = session.selectionBox!
        XCTAssertGreaterThan(box.minY, 5, "the curve only reaches three quarters of the way to its control points")
        XCTAssertEqual(box.minX, 10)
        XCTAssertEqual(box.maxX, 91)
    }

    func testPolygonClosesOnDoubleClick() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.polygon, p(10, 10), p(50, 10), settings: .pixelSharp)
        XCTAssertEqual(session.phase, .addingPoints)
        _ = session.press(at: p(50, 50))
        session.release()
        _ = session.press(at: p(10, 50), clickCount: 1)
        session.release()
        _ = session.press(at: p(10, 50), clickCount: 2)
        session.release()
        XCTAssertEqual(session.phase, .editing)
        XCTAssertEqual(session.shape.geometry, .polygon([p(10, 10), p(50, 10), p(50, 50), p(10, 50)]))
        XCTAssertEqual(session.rendered(with: .pixelSharp)[p(10, 30)], .black, "closing side drawn")
    }

    func testPolygonClosesWhenClickingTheFirstCorner() {
        var bitmap = Bitmap(width: 60, height: 60)
        var session = bitmap.dragShape(.polygon, p(10, 10), p(50, 10), settings: .pixelSharp)
        _ = session.press(at: p(30, 50))
        session.release()
        _ = session.press(at: p(11, 11))
        XCTAssertEqual(session.phase, .editing)
        XCTAssertEqual(session.shape.points.count, 3)
    }

    // MARK: New shapes

    func testEveryBoxShapeDrawsAClosedOutlineInBothModes() {
        for kind in ShapeKind.allCases {
            for smooth in [false, true] {
                var settings = ToolSettings.pixelSharp
                settings.smoothEdges = smooth
                var bitmap = Bitmap(width: 50, height: 50)
                bitmap.drawShapeForTest(kind, from: p(5, 5), to: p(44, 44), settings: settings)
                var probe = bitmap
                probe.floodFill(from: p(0, 0), with: red)
                // A point well inside: the middle of the corners, or of the box.
                let centre = kind.vertices(in: CGRect(x: 5, y: 5, width: 40, height: 40)).map { v in
                    p(Int(v.map(\.x).reduce(0, +) / CGFloat(v.count)), Int(v.map(\.y).reduce(0, +) / CGFloat(v.count)))
                } ?? p(25, 25)
                XCTAssertNotEqual(probe[centre], red, "\(kind) smooth=\(smooth) leaks")
                XCTAssertEqual(bitmap[p(0, 0)], .white, "\(kind) drew outside its box")
            }
        }
    }

    func testArrowsPointTheRightWay() {
        func tip(_ kind: ShapeKind) -> CGPoint {
            let v = kind.vertices(in: CGRect(x: 0, y: 0, width: 10, height: 10))!
            return v[3]
        }
        XCTAssertEqual(tip(.rightArrow), CGPoint(x: 10, y: 5))
        XCTAssertEqual(tip(.leftArrow), CGPoint(x: 0, y: 5))
        XCTAssertEqual(tip(.downArrow), CGPoint(x: 5, y: 10))
        XCTAssertEqual(tip(.upArrow), CGPoint(x: 5, y: 0))
    }

    func testPentagonFillsItsBox() {
        let v = ShapeKind.pentagon.vertices(in: CGRect(x: 0, y: 0, width: 100, height: 100))!
        XCTAssertEqual(v.map(\.y).min()!, 0, accuracy: 1e-9)
        XCTAssertEqual(v.map(\.y).max()!, 100, accuracy: 1e-9)
        XCTAssertEqual(v.map(\.x).min()!, 0, accuracy: 1e-9)
        XCTAssertEqual(v.map(\.x).max()!, 100, accuracy: 1e-9)
    }
}

private extension Bitmap {
    mutating func drawShapeForTest(_ kind: ShapeKind, from a: PixelPoint, to b: PixelPoint, settings: ToolSettings) {
        DrawnShape(geometry: .box(kind, a, b), button: .primary).draw(on: &self, settings: settings)
    }
}
