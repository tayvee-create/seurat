import XCTest
@testable import SeuratEngine

final class JPEGSizeTests: XCTestCase {
    /// Busy enough that quality matters to the size.
    private func noisy(width: Int, height: Int) -> Bitmap {
        var bitmap = Bitmap(width: width, height: height)
        var seed: UInt32 = 12345
        for y in 0..<height {
            for x in 0..<width {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let n = UInt8(seed >> 24)
                bitmap.setPixel(PixelPoint(x: x, y: y), to: Color32(red: n, green: UInt8(x % 256), blue: UInt8((y * 3) % 256)))
            }
        }
        return bitmap
    }

    func testFitsUnderTheLimitAtTheBestQuality() throws {
        let picture = noisy(width: 400, height: 300)
        let full = try XCTUnwrap(picture.jpegData(quality: 1)).count
        let limit = full / 3
        let result = try XCTUnwrap(picture.jpegData(under: limit))
        XCTAssertLessThanOrEqual(result.data.count, limit)
        XCTAssertGreaterThan(result.quality, 0)
        XCTAssertLessThan(result.quality, 1)
        // One step better would have been too big.
        let better = try XCTUnwrap(picture.jpegData(quality: result.quality + 0.01)).count
        XCTAssertGreaterThan(better, limit)
    }

    func testSmallPicturesKeepFullQuality() throws {
        let result = try XCTUnwrap(Bitmap(width: 50, height: 50).jpegData(under: 1_000_000))
        XCTAssertEqual(result.quality, 1)
    }

    func testImpossibleLimitGivesNil() {
        XCTAssertNil(noisy(width: 400, height: 300).jpegData(under: 500))
    }
}
