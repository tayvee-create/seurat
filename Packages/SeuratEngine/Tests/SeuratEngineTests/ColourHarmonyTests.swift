import XCTest
@testable import SeuratEngine

final class ColourHarmonyTests: XCTestCase {
    private let bases = ["#FF0000", "#3C9A5A", "#22B14C", "#FFAEC9", "#2240B1", "#8B6B4A", "#FFD400"]
        .compactMap { Color32(hex: $0) }

    func testCountsAndBaseIncluded() {
        for base in bases {
            for harmony in ColourHarmony.allCases {
                let colours = harmony.colours(for: base)
                XCTAssertEqual(colours.count, harmony.hueOffsets.count)
                XCTAssertTrue(colours.contains(base), "\(harmony.rawValue) \(base.hexString)")
            }
        }
    }

    /// The point of OKLCH: every colour in a hue harmony looks as bright as the base.
    func testHueHarmoniesKeepPerceivedLightness() {
        for base in bases {
            let target = OKLCH(base)
            for harmony in ColourHarmony.allCases where harmony != .monochromatic {
                for colour in harmony.colours(for: base) {
                    let lch = OKLCH(colour)
                    // Within rounding to whole RGB values.
                    XCTAssertEqual(lch.lightness, target.lightness, accuracy: 0.006, "\(harmony.rawValue) \(base.hexString) → \(colour.hexString)")
                    // Never more intense than the base; less only where the screen can't show it.
                    XCTAssertLessThanOrEqual(lch.chroma, target.chroma + 0.006)
                }
            }
        }
    }

    func testHuesTurnByTheHarmonyAngles() {
        let base = Color32(hex: "#3C9A5A")!
        let baseHue = OKLCH(base).hue
        for harmony in ColourHarmony.allCases where harmony != .monochromatic {
            for (colour, offset) in zip(harmony.colours(for: base), harmony.hueOffsets) {
                var turn = (OKLCH(colour).hue - baseHue).truncatingRemainder(dividingBy: 360)
                if turn < -180 { turn += 360 }
                if turn > 180 { turn -= 360 }
                var expected = offset.truncatingRemainder(dividingBy: 360)
                if expected > 180 { expected -= 360 }
                XCTAssertEqual(turn, expected, accuracy: 3, "\(harmony.rawValue) \(offset)°")
            }
        }
    }

    func testComplementOfRedIsCyanBlueAtRedsLightness() {
        let colours = ColourHarmony.complementary.colours(for: Color32(hex: "#FF0000")!)
        let complement = colours[1]
        XCTAssertGreaterThan(complement.blue, complement.red)
        XCTAssertGreaterThan(complement.green, complement.red)
        XCTAssertEqual(OKLCH(complement).lightness, OKLCH(colours[0]).lightness, accuracy: 0.006)
    }

    func testMonochromaticKeepsHueAndRunsDarkToLight() {
        for base in bases {
            let colours = ColourHarmony.monochromatic.colours(for: base)
            XCTAssertEqual(colours[2], base)
            let lightness = colours.map { OKLCH($0).lightness }
            XCTAssertEqual(lightness, lightness.sorted(), base.hexString)
            for colour in colours where OKLCH(colour).chroma > 0.03 {
                XCTAssertEqual(OKLCH(colour).hue, OKLCH(base).hue, accuracy: 4, base.hexString)
            }
        }
    }

    func testGreysHaveNoHue() {
        XCTAssertFalse(ColourHarmony.hasHue(Color32(hex: "#808080")!))
        XCTAssertFalse(ColourHarmony.hasHue(.white))
        XCTAssertFalse(ColourHarmony.hasHue(.black))
        XCTAssertTrue(ColourHarmony.hasHue(Color32(hex: "#FF0000")!))
    }

    func testOKLCHRoundTrip() {
        for base in bases {
            XCTAssertEqual(OKLCH(base).color, base)
        }
    }
}
