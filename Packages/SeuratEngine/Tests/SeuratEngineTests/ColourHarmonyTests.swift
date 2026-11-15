import XCTest
@testable import SeuratEngine

final class ColourHarmonyTests: XCTestCase {
    private let red = Color32(red: 255, green: 0, blue: 0)

    private func hex(_ harmony: ColourHarmony, _ base: Color32) -> [String] {
        harmony.colours(for: base).map(\.hexString)
    }

    func testHueTurnsFromPureRed() {
        XCTAssertEqual(hex(.complementary, red), ["#FF0000", "#00FFFF"])
        XCTAssertEqual(hex(.analogous, red), ["#FF0080", "#FF0000", "#FF8000"])
        XCTAssertEqual(hex(.triadic, red), ["#FF0000", "#00FF00", "#0000FF"])
        XCTAssertEqual(hex(.tetradic, red), ["#FF0000", "#80FF00", "#00FFFF", "#7F00FF"])
    }

    func testCountsAndBaseIncluded() {
        let base = Color32(hex: "#3C9A5A")!
        for harmony in ColourHarmony.allCases {
            let colours = harmony.colours(for: base)
            XCTAssertEqual(colours.count, harmony.hueOffsets.count)
            XCTAssertTrue(colours.contains(base), harmony.rawValue)
        }
    }

    func testHueHarmoniesKeepSaturationAndLightness() {
        let base = Color32(hex: "#3C9A5A")!
        let target = HSL(base)
        for harmony in ColourHarmony.allCases where harmony != .monochromatic {
            for colour in harmony.colours(for: base) {
                XCTAssertEqual(HSL(colour).saturation, target.saturation, accuracy: 0.02)
                XCTAssertEqual(HSL(colour).luminance, target.luminance, accuracy: 0.01)
            }
        }
    }

    func testMonochromaticKeepsHueAndRunsDarkToLight() {
        let base = Color32(hex: "#3C9A5A")!
        let colours = ColourHarmony.monochromatic.colours(for: base)
        XCTAssertEqual(colours[2], base)
        XCTAssertEqual(Set(colours).count, 5)
        let lightness = colours.map { HSL($0).luminance }
        XCTAssertEqual(lightness, lightness.sorted())
        for colour in colours {
            XCTAssertEqual(HSL(colour).hue * 360, HSL(base).hue * 360, accuracy: 2)
        }
    }

    func testGreysHaveNoHue() {
        XCTAssertFalse(ColourHarmony.hasHue(Color32(hex: "#808080")!))
        XCTAssertFalse(ColourHarmony.hasHue(.white))
        XCTAssertTrue(ColourHarmony.hasHue(red))
    }
}
