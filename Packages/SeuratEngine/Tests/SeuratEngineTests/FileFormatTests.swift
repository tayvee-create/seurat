import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import SeuratEngine

final class FileFormatTests: XCTestCase {
    /// Blocks of a few flat colours, the kind of picture Paint makes.
    private func picture() -> Bitmap {
        var b = Bitmap(width: 40, height: 30)
        b.fillRect(origin: PixelPoint(x: 0, y: 0), width: 20, height: 15, color: Color32(red: 237, green: 28, blue: 36))
        b.fillRect(origin: PixelPoint(x: 20, y: 15), width: 20, height: 15, color: Color32(red: 0, green: 162, blue: 232))
        return b
    }

    func testLosslessFormatsRoundTripExactly() throws {
        for type in [UTType.png, .bmp, .tiff, .gif] {
            let data = try XCTUnwrap(picture().encoded(as: type), "\(type) didn't encode")
            XCTAssertEqual(Bitmap(imageData: data), picture(), "\(type) changed the pixels")
        }
    }

    func testLossyFormatsAreCloseAndOpaque() throws {
        for type in [UTType.jpeg, .heic] {
            let data = try XCTUnwrap(picture().encoded(as: type), "\(type)")
            let decoded = try XCTUnwrap(Bitmap(imageData: data))
            XCTAssertEqual(decoded.width, 40)
            // Lossy, so check the middle of a block is close to the original colour.
            let red = try XCTUnwrap(decoded[PixelPoint(x: 8, y: 7)])
            XCTAssertEqual(Double(red.red), 237, accuracy: 12, "\(type)")
            XCTAssertEqual(Double(red.green), 28, accuracy: 12, "\(type)")
        }
    }

    func testFilesStartWithTheirFormatsSignature() throws {
        func prefix(_ type: UTType) throws -> [UInt8] { Array(try XCTUnwrap(picture().encoded(as: type)).prefix(4)) }
        XCTAssertEqual(try prefix(.bmp).prefix(2), [0x42, 0x4D])               // "BM"
        XCTAssertEqual(try prefix(.gif), [0x47, 0x49, 0x46, 0x38])            // "GIF8"
        XCTAssertEqual(try prefix(.jpeg).prefix(2), [0xFF, 0xD8])
        XCTAssertEqual(try prefix(.png), [0x89, 0x50, 0x4E, 0x47])
    }

    /// A TIFF of `bitmap` tagged with `orientation`, as cameras and phones write them.
    private func tiff(_ bitmap: Bitmap, orientation: CGImagePropertyOrientation) throws -> Data {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, bitmap.makeCGImage(),
                                   [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    func testOrientationTagIsHonouredExactly() throws {
        // 3 × 2 with every pixel different, so any wrong turn or mirror shows.
        let w = 3, h = 2
        let stored = Bitmap(width: w, height: h, pixels: (0..<w * h).map { 0xFF00_0000 | UInt32($0 * 40) << 8 | 0x10 })
        // Where the stored pixel (x, y) is seen, for each EXIF orientation.
        let placements: [(CGImagePropertyOrientation, (Int, Int) -> (Int, Int))] = [
            (.up, { x, y in (x, y) }),
            (.upMirrored, { x, y in (w - 1 - x, y) }),
            (.down, { x, y in (w - 1 - x, h - 1 - y) }),
            (.downMirrored, { x, y in (x, h - 1 - y) }),
            (.leftMirrored, { x, y in (y, x) }),
            (.right, { x, y in (h - 1 - y, x) }),
            (.rightMirrored, { x, y in (h - 1 - y, w - 1 - x) }),
            (.left, { x, y in (y, w - 1 - x) }),
        ]
        for (orientation, place) in placements {
            let data = try tiff(stored, orientation: orientation)
            let decoded = try XCTUnwrap(Bitmap(imageData: data))
            let size = try XCTUnwrap(Bitmap.pixelSize(ofImageData: data))
            XCTAssertEqual(size.width, decoded.width, "\(orientation)")
            XCTAssertEqual(size.height, decoded.height, "\(orientation)")
            for y in 0..<h {
                for x in 0..<w {
                    let (dx, dy) = place(x, y)
                    XCTAssertEqual(decoded[PixelPoint(x: dx, y: dy)], stored[PixelPoint(x: x, y: y)],
                                   "orientation \(orientation.rawValue), stored pixel (\(x), \(y))")
                }
            }
        }
    }
}
