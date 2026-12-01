import XCTest
@testable import SeuratEngine

final class SubjectCutoutTests: XCTestCase {
    /// A 4×1 picture: red, green, blue, white, with the middle two as the subject.
    private let picture: Bitmap = {
        var bitmap = Bitmap(width: 4, height: 1)
        bitmap.setPixel(PixelPoint(x: 0, y: 0), to: Color32(red: 255, green: 0, blue: 0))
        bitmap.setPixel(PixelPoint(x: 1, y: 0), to: Color32(red: 0, green: 255, blue: 0))
        bitmap.setPixel(PixelPoint(x: 2, y: 0), to: Color32(red: 0, green: 0, blue: 255))
        return bitmap
    }()
    private let mask: [UInt8] = [0, 255, 255, 0]

    func testSubjectKeepsOnlyTheSubject() {
        let subject = SubjectCutout.subject(of: picture, mask: mask)
        XCTAssertEqual(subject.pixels[0], 0)
        XCTAssertEqual(subject.pixels[1], picture.pixels[1])
        XCTAssertEqual(subject.pixels[2], picture.pixels[2])
        XCTAssertEqual(subject.pixels[3], 0)
    }

    func testSoftEdgesArePartlySeeThrough() {
        let subject = SubjectCutout.subject(of: Bitmap(width: 1, height: 1, fill: .white), mask: [128])
        XCTAssertEqual(subject.pixels[0], 0x8080_8080)
    }

    func testRemovingBackgroundFillsIt() {
        let grey = Color32(red: 200, green: 200, blue: 200)
        let result = SubjectCutout.removingBackground(of: picture, mask: mask, fill: grey)
        XCTAssertEqual(result.pixels[0], grey.argb)
        XCTAssertEqual(result.pixels[1], picture.pixels[1])
        XCTAssertEqual(result.pixels[2], picture.pixels[2])
        XCTAssertEqual(result.pixels[3], grey.argb)
    }

    func testRemovingBackgroundLeavesSeeThroughPixelsAlone() {
        // Outside a free-form selection the pixels are see-through and must stay so,
        // or stamping the result would paint over the rest of the picture.
        var lasso = picture
        lasso.pixels[0] = 0
        let result = SubjectCutout.removingBackground(of: lasso, mask: mask, fill: .white)
        XCTAssertEqual(result.pixels[0], 0)
        XCTAssertEqual(result.pixels[3], Color32.white.argb)
    }

    func testSubjectBounds() {
        XCTAssertEqual(SubjectCutout.subjectBounds(of: mask, width: 4, height: 1),
                       PixelRect(PixelPoint(x: 1, y: 0), PixelPoint(x: 2, y: 0)))
        XCTAssertEqual(SubjectCutout.subjectBounds(of: [0, 0, 0, 0, 0, 200], width: 3, height: 2),
                       PixelRect(PixelPoint(x: 2, y: 1), PixelPoint(x: 2, y: 1)))
        XCTAssertNil(SubjectCutout.subjectBounds(of: [0, 3, 0, 0], width: 4, height: 1))
    }
}
