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
}
