import XCTest
@testable import SeuratEngine

final class PatchTests: XCTestCase {
    let red = Color32(red: 255, green: 0, blue: 0)

    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    func testPatchRestoresAndOnlyStoresTheChangedArea() {
        let before = Bitmap(width: 1000, height: 800)
        var after = before
        after.fillRect(origin: p(100, 200), width: 30, height: 20, color: red)
        let patch = BitmapPatch(restoring: before, from: after)
        XCTAssertEqual(patch.applied(to: after), before)
        XCTAssertEqual(patch.byteCount, 30 * 20 * 4, "just the changed rectangle")
    }

    func testIdenticalPicturesNeedNothing() {
        let picture = Bitmap(width: 50, height: 50)
        let patch = BitmapPatch(restoring: picture, from: picture)
        XCTAssertEqual(patch.byteCount, 0)
        XCTAssertEqual(patch.applied(to: picture), picture)
    }

    func testSizeChangesKeepTheWholePicture() {
        let before = Bitmap(width: 50, height: 40, fill: red)
        let after = Bitmap(width: 20, height: 20)
        let patch = BitmapPatch(restoring: before, from: after)
        XCTAssertEqual(patch.applied(to: after), before)
    }

    func testChangesAtTheEdgesAreFound() {
        let before = Bitmap(width: 30, height: 30)
        var after = before
        after.setPixel(p(0, 29), to: red)
        after.setPixel(p(29, 0), to: red)
        XCTAssertEqual(BitmapPatch.differingRect(before, after), PixelRect(p(0, 0), p(29, 29)))
        XCTAssertEqual(BitmapPatch(restoring: before, from: after).applied(to: after), before)
    }

    // MARK: Incremental rendering matches a full redraw

    func testShapeIncrementalRenderMatchesFullRender() {
        var picture = Bitmap(width: 300, height: 200)
        picture.fillRect(origin: p(50, 50), width: 100, height: 60, color: red)
        for smooth in [true, false] {
            var settings = ToolSettings()
            settings.smoothEdges = smooth
            settings.lineWidth = 8
            for tool in [Tool.ellipse, .rightArrow, .line] {
                var session = ShapeSession(tool: tool, button: .primary, at: p(20, 20), original: picture)
                var live = picture
                for point in [p(250, 150), p(80, 180), p(290, 30), p(150, 100)] {
                    session.drag(to: point)
                    session.render(onto: &live, settings: settings)
                    let full = session.rendered(with: settings)
                    XCTAssertNil(BitmapPatch.differingRect(live, full), "\(tool) smooth=\(smooth) at \(point) bounds \(session.shape.bounds)")
                }
            }
        }
    }

    func testSelectionIncrementalRenderMatchesFullRender() {
        var picture = Bitmap(width: 300, height: 200)
        picture.fillRect(origin: p(50, 50), width: 100, height: 60, color: red)
        var session = SelectionSession(mode: .rectangle, at: p(40, 40), original: picture, fillColor: .white)
        session.drag(to: p(160, 120))
        session.release()
        _ = session.press(at: p(100, 80))
        var live = picture
        for point in [p(200, 150), p(20, 10), p(140, 60)] {
            session.drag(to: point)
            session.render(onto: &live, settings: ToolSettings())
            XCTAssertEqual(live, session.rendered(with: ToolSettings()), "at \(point)")
        }
    }
}

final class ChangeAreaTests: XCTestCase {
    private func p(_ x: Int, _ y: Int) -> PixelPoint { PixelPoint(x: x, y: y) }

    /// Every pixel a move changes lies inside the area it reports.
    func testStrokesReportWhereTheyChangedPixels() {
        var base = Bitmap(width: 200, height: 200)
        base.fillRect(origin: p(0, 0), width: 100, height: 200, color: .black)
        for tool in [Tool.pencil, .eraser, .brush] {
            for kind in tool == .brush ? BrushKind.allCases : [.brush] {
                var settings = ToolSettings()
                settings.brushKind = kind
                settings.lineWidth = 8
                settings.pencilSize = 4
                settings.foreground = Color32(red: 200, green: 30, blue: 30)
                var bitmap = base
                var stroke = Stroke(tool: tool, button: .primary, settings: settings, at: p(30, 30), on: &bitmap)
                for point in [p(80, 60), p(150, 120), p(60, 170)] {
                    let before = bitmap
                    stroke.move(to: point, on: &bitmap)
                    if let changed = BitmapPatch.differingRect(before, bitmap) {
                        let reported = stroke.lastChange!
                        XCTAssertTrue(reported.minX <= changed.minX && reported.minY <= changed.minY
                                      && reported.maxX >= changed.maxX && reported.maxY >= changed.maxY,
                                      "\(tool) \(kind): changed \(changed) outside reported \(reported)")
                    }
                }
            }
        }
    }

    func testShapeRenderReportsWhereItChangedPixels() {
        let original = Bitmap(width: 300, height: 200)
        var session = ShapeSession(tool: .ellipse, button: .primary, at: p(20, 20), original: original)
        var live = original
        var settings = ToolSettings()
        settings.lineWidth = 8
        for point in [p(250, 150), p(80, 180), p(290, 30)] {
            session.drag(to: point)
            let before = live
            let reported = session.render(onto: &live, settings: settings)!
            if let changed = BitmapPatch.differingRect(before, live) {
                XCTAssertTrue(reported.minX <= changed.minX && reported.minY <= changed.minY
                              && reported.maxX >= changed.maxX && reported.maxY >= changed.maxY)
            }
        }
    }
}
