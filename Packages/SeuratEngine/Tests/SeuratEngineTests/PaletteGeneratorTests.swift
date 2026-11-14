import XCTest
@testable import SeuratEngine

final class PaletteGeneratorTests: XCTestCase {
    private let references = ["#FFAEC9", "#8B6B4A", "#FF0000", "#7A8B99", "#5B1A3C", "#808080", "#000000", "#FFFFFF"]
        .compactMap { Color32(hex: $0) }

    func testSevenFamiliesOfFiveShades() {
        for reference in references {
            let palette = PaletteGenerator.palette(for: reference)
            XCTAssertEqual(palette.reference, reference)
            XCTAssertEqual(palette.families.map(\.name), ["Red", "Orange", "Yellow", "Green", "Blue", "Violet", "Purple"])
            XCTAssertTrue(palette.families.allSatisfy { $0.shades.count == 5 })
        }
    }

    func testShadesRunDarkToLight() {
        for reference in references {
            for family in PaletteGenerator.palette(for: reference).families {
                let lightness = family.shades.map { PaletteGenerator.oklch($0).0 }
                for (darker, lighter) in zip(lightness, lightness.dropFirst()) {
                    XCTAssertLessThan(darker, lighter, "\(reference.hexString) \(family.name)")
                }
            }
        }
    }

    func testAesthetics() {
        func aesthetic(_ hex: String) -> PaletteGenerator.Aesthetic {
            PaletteGenerator.analyse(Color32(hex: hex)!).aesthetic
        }
        XCTAssertEqual(aesthetic("#FFAEC9"), .pastel)
        XCTAssertEqual(aesthetic("#8B6B4A"), .earthy)
        XCTAssertEqual(aesthetic("#FF0000"), .vibrant)
        XCTAssertEqual(aesthetic("#5B1A3C"), .rich)
        XCTAssertEqual(PaletteGenerator.analyse(Color32(hex: "#FFAEC9")!).temperature, .warm)
        XCTAssertEqual(PaletteGenerator.analyse(Color32(hex: "#808080")!).temperature, .neutral)
    }

    func testVibrantReferenceGivesStrongerColoursThanPastel() {
        func averageChroma(_ hex: String) -> Double {
            let shades = PaletteGenerator.palette(for: Color32(hex: hex)!).families.flatMap(\.shades)
            return shades.map { PaletteGenerator.oklch($0).1 }.reduce(0, +) / Double(shades.count)
        }
        XCTAssertGreaterThan(averageChroma("#FF0000"), averageChroma("#FFAEC9") * 1.25)
        // Pastels stay soft.
        XCTAssertLessThanOrEqual(averageChroma("#FFAEC9"), 0.121)
    }

    func testFamiliesStayDistinctEvenFromGrey() {
        let middles = PaletteGenerator.palette(for: .init(red: 128, green: 128, blue: 128)).families.map { $0.shades[2] }
        XCTAssertEqual(Set(middles).count, 7)
        for color in middles { XCTAssertGreaterThan(PaletteGenerator.oklch(color).1, 0.015) }
    }

    func testTextListsEveryHexCode() {
        let palette = PaletteGenerator.palette(for: Color32(hex: "#FFAEC9")!)
        let lines = palette.text.split(separator: "\n")
        XCTAssertEqual(lines.count, 8)
        XCTAssertTrue(lines[0].hasPrefix("Reference: #FFAEC9 (Pastel, warm)"))
        XCTAssertTrue(lines[1].hasPrefix("Red: #"))
        XCTAssertEqual(lines[7].components(separatedBy: ", ").count, 5)
    }
}
