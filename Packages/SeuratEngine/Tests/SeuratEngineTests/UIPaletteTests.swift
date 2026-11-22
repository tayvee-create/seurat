import XCTest
@testable import SeuratEngine

final class UIPaletteTests: XCTestCase {
    let teal = Color32(argb: 0xFF2E_6F73)

    func testSixColoursDarkToLight() {
        let colours = UIPalette.colours(for: teal, accent: .nearComplement)
        XCTAssertEqual(colours.count, UIPalette.Role.allCases.count)
        let lightness = colours.prefix(5).map { OKLCH($0).lightness }
        XCTAssertEqual(lightness, lightness.sorted(), "steps get lighter")
        XCTAssertEqual(lightness[0], 0.18, accuracy: 0.01)
        XCTAssertEqual(lightness[4], 0.94, accuracy: 0.01)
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

    func testTheColourItselfIsInThePalette() {
        let paleYellow = Color32(argb: 0xFFFA_F07D)
        let colours = UIPalette.colours(for: paleYellow, accent: .earthy)
        XCTAssertEqual(colours[4], paleYellow, "a very pale colour becomes the neutral")
        XCTAssertEqual(UIPalette.colours(for: teal, accent: .split)[2], teal, "a mid colour takes the mid step")
        let navy = Color32(red: 20, green: 30, blue: 80)
        XCTAssertTrue(UIPalette.colours(for: navy, accent: .split)[0...1].contains(navy), "a dark colour takes a dark step")
    }

    func testDarkYellowsWarmTowardsGold() {
        let paleYellow = Color32(argb: 0xFFFA_F07D)
        let hue = OKLCH(paleYellow).hue
        let colours = UIPalette.colours(for: paleYellow, accent: .earthy)
        XCTAssertLessThan(OKLCH(colours[1]).hue, hue - 10, "the dark step turns towards orange")
        XCTAssertEqual(UIPalette.warming(hue: 200, lightness: 0.2), 0, "other hues stay put")
        XCTAssertEqual(UIPalette.warming(hue: 100, lightness: 0.75), 0, "no warming at the light step")
    }

    func testLadderIsFittedRoundTheColour() {
        // A pale colour as the neutral: the steps below it are evenly spaced.
        let colours = UIPalette.colours(for: Color32(argb: 0xFFFA_F07D), accent: .complementary)
        let lightness = colours.prefix(5).map { OKLCH($0).lightness }
        let gaps = zip(lightness, lightness.dropFirst()).map { $1 - $0 }
        for gap in gaps { XCTAssertEqual(gap, gaps[0], accuracy: 0.02) }
    }

    func testStepsKeepTheColoursStrength() {
        // A soft pastel gives soft steps, not vivid ones.
        let pink = Color32(argb: 0xFFF4_B6C8)
        let strength = OKLCH(pink).chroma / OKLCH.maxChroma(lightness: OKLCH(pink).lightness, hue: OKLCH(pink).hue)
        for colour in UIPalette.colours(for: pink, accent: .analogous)[1...3] where colour != pink {
            let lch = OKLCH(colour)
            let own = lch.chroma / OKLCH.maxChroma(lightness: lch.lightness, hue: lch.hue)
            XCTAssertLessThan(own, strength + 0.1)
        }
    }

    func testBlueAccentIsGoldenNotMustard() {
        let accent = OKLCH(UIPalette.colours(for: Color32(argb: 0xFF2E_36D1), accent: .complementary)[5])
        XCTAssertGreaterThan(accent.lightness, 0.72, "yellows are vivid only when light")
        XCTAssertGreaterThan(accent.chroma, 0.12)
    }
}
