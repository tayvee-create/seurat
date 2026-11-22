import XCTest
@testable import SeuratEngine

final class UIPaletteTests: XCTestCase {
    let teal = Color32(argb: 0xFF2E_6F73)

    func testSixColoursDarkToLight() {
        let colours = UIPalette.colours(for: teal, accent: .nearComplement)
        XCTAssertEqual(colours.count, UIPalette.Role.allCases.count)
        let lightness = colours.prefix(5).map { OKLCH($0).lightness }
        XCTAssertEqual(lightness, lightness.sorted(), "steps get lighter")
        XCTAssertEqual(lightness[0], 0.17, accuracy: 0.01)
        XCTAssertEqual(lightness[4], 0.9, accuracy: 0.01)
    }

    func testRampKeepsTheHue() {
        let colours = UIPalette.colours(for: teal, accent: .complementary)
        let hue = OKLCH(teal).hue
        for colour in colours[1...3] {
            XCTAssertEqual(OKLCH(colour).hue, hue, accuracy: 4)
        }
    }

    func testAccentHue() {
        let hue = OKLCH(teal).hue
        let accent = UIPalette.colours(for: teal, accent: .complementary)[5]
        let turn = (OKLCH(accent).hue - hue + 360).truncatingRemainder(dividingBy: 360)
        XCTAssertEqual(turn, 180, accuracy: 4)
        // Teal's near-complement is an orange, as in the teal-and-orange look.
        let near = OKLCH(UIPalette.colours(for: teal, accent: .nearComplement)[5]).hue
        XCTAssertTrue((30...70).contains(near), "near-complement of teal is orange, got \(near)")
        let earthy = UIPalette.colours(for: teal, accent: .earthy)[5]
        XCTAssertEqual(OKLCH(earthy).hue, 75, accuracy: 4)
    }

    func testNeutralIsPaleAndNearlyGrey() {
        let neutral = OKLCH(UIPalette.colours(for: teal, accent: .split)[4])
        XCTAssertLessThan(neutral.chroma, 0.035)
    }

    func testHueShiftTurnsLighterSteps() {
        let hue = OKLCH(teal).hue
        let light = UIPalette.colours(for: teal, accent: .analogous, hueShift: 20)[3]
        XCTAssertEqual(OKLCH(light).hue, hue + 40, accuracy: 5)
    }

    func testGreyStillMakesAPalette() {
        let colours = UIPalette.colours(for: Color32(red: 128, green: 128, blue: 128), accent: .complementary)
        XCTAssertEqual(Set(colours).count, 6)
    }

    func testText() {
        let text = UIPalette.text(UIPalette.colours(for: teal, accent: .earthy))
        XCTAssertEqual(text.split(separator: "\n").count, 6)
        XCTAssertTrue(text.hasPrefix("Near-black  #"))
    }

    func testSavedKeepsSettingsAndColours() {
        let saved = UIPalette.Saved(reference: teal, accent: .split, hueShift: 10)
        XCTAssertEqual(saved.colours, UIPalette.colours(for: teal, accent: .split, hueShift: 10))
        XCTAssertTrue(saved.matches(reference: teal, accent: .split, hueShift: 10))
        XCTAssertFalse(saved.matches(reference: teal, accent: .split, hueShift: 0))
        XCTAssertFalse(saved.matches(reference: teal, accent: .earthy, hueShift: 10))
    }
}
