import XCTest
@testable import SeuratEngine

final class ColorConversionTests: XCTestCase {
    func testHexRoundTrip() {
        let color = Color32(red: 0x12, green: 0xAB, blue: 0xEF)
        XCTAssertEqual(color.hexString, "#12ABEF")
        XCTAssertEqual(Color32(hex: "#12abef"), color)
        XCTAssertEqual(Color32(hex: " 12ABEF "), color)
    }

    func testShortHexAndRejects() {
        XCTAssertEqual(Color32(hex: "#f80"), Color32(red: 0xFF, green: 0x88, blue: 0x00))
        XCTAssertNil(Color32(hex: "#12345"))
        XCTAssertNil(Color32(hex: "#GGGGGG"))
        XCTAssertNil(Color32(hex: ""))
    }

    func testHSLOfPrimariesAndGreys() {
        XCTAssertEqual(HSL(Color32(red: 255, green: 0, blue: 0)), HSL(hue: 0, saturation: 1, luminance: 0.5))
        XCTAssertEqual(HSL(Color32(red: 0, green: 0, blue: 255)).hue, 2 / 3, accuracy: 1e-9)
        let grey = HSL(Color32(red: 128, green: 128, blue: 128))
        XCTAssertEqual(grey.saturation, 0)
        XCTAssertEqual(grey.luminance, 128 / 255, accuracy: 1e-9)
    }

    func testHSLRoundTripsEveryPaletteishColour() {
        for r in stride(from: 0, through: 255, by: 17) {
            for g in stride(from: 0, through: 255, by: 51) {
                for b in stride(from: 0, through: 255, by: 85) {
                    let color = Color32(red: UInt8(r), green: UInt8(g), blue: UInt8(b))
                    XCTAssertEqual(HSL(color).color, color, color.hexString)
                }
            }
        }
    }
}
