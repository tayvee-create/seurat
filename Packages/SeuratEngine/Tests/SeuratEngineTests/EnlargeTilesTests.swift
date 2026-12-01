import XCTest
@testable import SeuratEngine

final class EnlargeTilesTests: XCTestCase {
    /// A picture of distinct pixels, so any misplaced tile shows.
    private func pattern(width: Int, height: Int) -> Bitmap {
        var bitmap = Bitmap(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width {
                bitmap.setPixel(PixelPoint(x: x, y: y),
                                to: Color32(red: UInt8(x % 256), green: UInt8(y % 256), blue: UInt8((x * 7 + y * 13) % 256)))
            }
        }
        return bitmap
    }

    /// With a plain blocky 4× "model", tiling must give exactly the blocky 4× of
    /// the whole picture: every tile in the right place, no seams.
    func testTilesStitchSeamlessly() {
        for (width, height) in [(1, 1), (100, 37), (224, 224), (225, 449), (500, 300)] {
            let image = pattern(width: width, height: height)
            var calls = 0
            let result = EnlargeTiles.enlarge(image) { tile in
                calls += 1
                return tile.resized(width: tile.width * 4, height: tile.height * 4, smooth: false)
            }
            XCTAssertEqual(result, image.resized(width: width * 4, height: height * 4, smooth: false), "\(width)×\(height)")
            XCTAssertEqual(calls, EnlargeTiles.tileCount(width: width, height: height))
        }
    }

    func testProgressReachesOne() {
        var reported: [Double] = []
        _ = EnlargeTiles.enlarge(pattern(width: 300, height: 300), progress: { reported.append($0) }) {
            $0.resized(width: 1024, height: 1024, smooth: false)
        }
        XCTAssertEqual(reported.count, 4)
        XCTAssertEqual(reported.last, 1)
    }

    func testCoverageKeepsSeeThroughParts() {
        var original = Bitmap(width: 16, height: 1, fill: .white)
        for x in 8..<16 { original.pixels[x] = 0 }
        let enlarged = Bitmap(width: 64, height: 4, fill: .black)
        let result = EnlargeTiles.withCoverage(of: original, on: enlarged)
        XCTAssertEqual(result.pixels[4], Color32.black.argb)
        XCTAssertEqual(result.pixels[60], 0)
        // Opaque pictures are left exactly as enlarged.
        XCTAssertEqual(EnlargeTiles.withCoverage(of: Bitmap(width: 2, height: 1), on: Bitmap(width: 8, height: 4, fill: .black)), Bitmap(width: 8, height: 4, fill: .black))
    }
}
