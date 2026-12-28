import XCTest
@testable import SeuratEngine

final class AccessibleColoursTests: XCTestCase {
    private func hex(_ value: UInt32) -> Color32 { Color32(argb: 0xFF00_0000 | value) }

    func testContrastMatchesWCAG() {
        XCTAssertEqual(AccessibleColours.contrast(.black, .white), 21, accuracy: 0.01)
        XCTAssertEqual(AccessibleColours.contrast(.white, .white), 1, accuracy: 0.001)
        // Well-known values: #777777 on white is 4.48:1, just failing AA.
        XCTAssertEqual(AccessibleColours.contrast(hex(0x777777), .white), 4.48, accuracy: 0.01)
        XCTAssertEqual(AccessibleColours.contrast(hex(0x0000FF), .white), 8.59, accuracy: 0.01)
    }

    func testNearestPassesAndStaysClose() {
        let orange = hex(0xFF9900)
        for (other, ratio) in [(Color32.white, 4.5), (.white, 7), (.black, 4.5), (.black, 12), (hex(0x223344), 4.5), (hex(0xFFEEDD), 3)] {
            guard let fixed = AccessibleColours.nearest(to: orange, against: other, ratio: ratio) else {
                return XCTFail("no colour for \(other.hexString) at \(ratio)")
            }
            XCTAssertGreaterThanOrEqual(AccessibleColours.contrast(fixed, other), ratio)
            if AccessibleColours.contrast(orange, other) < ratio {
                // Only a little past the line: the nearest, not the most extreme.
                XCTAssertLessThan(AccessibleColours.contrast(fixed, other), ratio + 0.3)
            } else {
                XCTAssertEqual(fixed, orange, "already passes, so left alone")
            }
            // Same hue.
            XCTAssertEqual(OKLCH(fixed).hue, OKLCH(orange).hue, accuracy: 8)
        }
    }

    func testNearestLeavesPassingColourAlone() {
        XCTAssertEqual(AccessibleColours.nearest(to: .black, against: .white, ratio: 7), .black)
    }

    func testNearestImpossible() {
        // Nothing reaches 21:1 against mid grey.
        XCTAssertNil(AccessibleColours.nearest(to: hex(0x777777), against: hex(0x777777), ratio: 21))
    }

    func testPartnersAllReadClearly() {
        for base in [hex(0x3A7BD5), hex(0xFFD400), hex(0x808080), .white, hex(0x2E7D32)] {
            let partners = AccessibleColours.partners(for: base)
            XCTAssertFalse(partners.isEmpty)
            for partner in partners {
                XCTAssertGreaterThanOrEqual(AccessibleColours.contrast(partner.colour, base), 4.5, "\(partner.name) on \(base.hexString)")
            }
            XCTAssertEqual(Set(partners.map(\.colour)).count, partners.count, "no repeats")
        }
    }

    func testRedAndGreenLookAlikeWhenGreenBlind() {
        let red = hex(0xD32F2F), green = hex(0x388E3C)
        let normal = AccessibleColours.difference(red, green)
        let deut = AccessibleColours.difference(AccessibleColours.simulate(red, as: .deuteranopia),
                                                AccessibleColours.simulate(green, as: .deuteranopia))
        XCTAssertLessThan(deut, normal / 2)
        // Greys look the same to everyone.
        XCTAssertEqual(AccessibleColours.simulate(hex(0x808080), as: .protanopia).hexString, "#808080")
    }

    func testPartnersForWhiteComeFromTheInspiration() {
        let teal = Color32(red: 0x83, green: 0xCE, blue: 0xD0)
        for ratio in [4.5, 7] {
            let partners = AccessibleColours.partners(for: .white, inspiredBy: teal, ratio: ratio)
            XCTAssertEqual(partners.count, 7)
            for partner in partners { XCTAssertGreaterThanOrEqual(AccessibleColours.contrast(partner.colour, .white), ratio) }
        }
        // A colour with a hue of its own keeps its own partners.
        XCTAssertEqual(AccessibleColours.partners(for: teal, inspiredBy: .black), AccessibleColours.partners(for: teal))
        XCTAssertEqual(AccessibleColours.partners(for: .white, inspiredBy: .black), AccessibleColours.partners(for: .white))
    }

    func testPartnersThatCannotReachTheRatioAreLeftOut() {
        // Mid grey: neither black nor white gets to 7:1.
        XCTAssertTrue(AccessibleColours.partners(for: Color32(red: 119, green: 119, blue: 119), ratio: 7).isEmpty)
    }
}
