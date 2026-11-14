import XCTest
@testable import SeuratEngine

final class PaletteGeneratorTests: XCTestCase {
    private let references = ["#FFAEC9", "#8B6B4A", "#FF0000", "#3C9A5A", "#5B1A3C", "#808080"]
        .compactMap { Color32(hex: $0) }

    func testTwelveHuesIncludingTheReference() {
        for reference in references {
            let palette = PaletteGenerator.palette(for: reference)
            XCTAssertEqual(palette.columns.count, 12)
            XCTAssertTrue(palette.columns.contains { $0.matched == reference }, reference.hexString)
            XCTAssertEqual(Set(palette.columns.map(\.name)).count, 12)
            XCTAssertTrue(palette.columns.allSatisfy { $0.shades.count == 4 })
        }
    }

    func testMatchedColoursShareSaturationAndLuminance() {
        let green = Color32(hex: "#3C9A5A")!
        let target = HSL(green)
        let palette = PaletteGenerator.palette(for: green)
        XCTAssertEqual(Set(palette.columns.map(\.matched)).count, 12)
        for column in palette.columns {
            let hsl = HSL(column.matched)
            // Within rounding to whole RGB values.
            XCTAssertEqual(hsl.saturation, target.saturation, accuracy: 0.02, column.name)
            XCTAssertEqual(hsl.luminance, target.luminance, accuracy: 0.01, column.name)
        }
        // Hues 30° apart, in colour-wheel order.
        let hues = palette.columns.map { HSL($0.matched).hue * 360 }
        XCTAssertEqual(hues, hues.sorted())
        for (a, b) in zip(hues, hues.dropFirst()) { XCTAssertEqual(b - a, 30, accuracy: 1.5) }
    }

    func testShadesRunLightToDark() {
        for reference in references {
            for column in PaletteGenerator.palette(for: reference).columns {
                let luminance = ([column.shades[0], column.shades[1], column.matched, column.shades[2], column.shades[3]])
                    .map { HSL($0).luminance }
                for (lighter, darker) in zip(luminance, luminance.dropFirst()) {
                    XCTAssertGreaterThanOrEqual(lighter, darker, "\(reference.hexString) \(column.name)")
                }
            }
        }
    }

    func testGreyIsFlagged() {
        XCTAssertTrue(PaletteGenerator.palette(for: Color32(hex: "#808080")!).isGrey)
        XCTAssertFalse(PaletteGenerator.palette(for: Color32(hex: "#3C9A5A")!).isGrey)
    }

    func testAesthetics() {
        func aesthetic(_ hex: String) -> PaletteGenerator.Aesthetic {
            PaletteGenerator.analyse(Color32(hex: hex)!).aesthetic
        }
        XCTAssertEqual(aesthetic("#FFAEC9"), .pastel)
        XCTAssertEqual(aesthetic("#8B6B4A"), .earthy)
        XCTAssertEqual(aesthetic("#FF0000"), .vibrant)
        XCTAssertEqual(aesthetic("#5B1A3C"), .rich)
    }

    func testText() {
        let lines = PaletteGenerator.palette(for: Color32(hex: "#FF0000")!).text.split(separator: "\n")
        XCTAssertEqual(lines.count, 6)
        XCTAssertEqual(lines[0], "Reference: #FF0000 (sat 240, lum 120 of 240)")
        XCTAssertTrue(lines[1].hasPrefix("Matched: Red #FF0000, Orange #FF8000"))
        XCTAssertEqual(lines[2].components(separatedBy: ", ").count, 12)
    }
}
