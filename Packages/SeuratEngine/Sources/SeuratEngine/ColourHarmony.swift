import Foundation

/// Colour-theory harmonies of one base colour, worked out on the OKLCH colour wheel
/// so every colour in a harmony looks as bright as the base, whatever its hue (HSL
/// makes yellows look far brighter than blues at the same "lightness").
/// Each harmony keeps the base's lightness and chroma and turns its hue, except
/// Monochromatic, which keeps the hue and varies lightness and chroma. Where the
/// screen can't show a colour at the base's chroma, only the chroma comes down.
/// The base colour itself is always one of the colours, unchanged.
public enum ColourHarmony: String, CaseIterable, Sendable {
    case complementary = "Complementary"
    case analogous = "Analogous"
    case triadic = "Triadic"
    case tetradic = "Tetradic"
    case monochromatic = "Monochromatic"

    /// Hue turns in degrees, in the order the colours are shown; 0 is the base.
    public var hueOffsets: [Double] {
        switch self {
        case .complementary: [0, 180]
        case .analogous: [-30, 0, 30]
        case .triadic: [0, 120, 240]
        case .tetradic: [0, 90, 180, 270]
        case .monochromatic: [0, 0, 0, 0, 0]
        }
    }

    /// What the harmony is, in a sentence or two, for the Edit Colours dialog.
    public var meaning: String {
        switch self {
        case .complementary:
            "Complementary colours sit directly opposite each other on the colour wheel (180° apart), so they contrast as strongly as possible and make each other stand out."
        case .analogous:
            "Analogous colours sit side by side on the colour wheel (30° either side), so they blend smoothly and feel calm and natural, like a sunset or a forest."
        case .triadic:
            "Triadic colours are three colours spaced evenly around the colour wheel, a third of the way round (120°) from each other. Joined up on the wheel, they make an equilateral triangle, which is where the name comes from."
        case .tetradic:
            "Tetradic colours are four colours spaced evenly around the colour wheel (90° apart), making a square; they give the richest mix, so it helps to let one colour lead."
        case .monochromatic:
            "Monochromatic colours are lighter and darker shades of a single hue, so they always go together and give a clean, unified look."
        }
    }

    /// Monochromatic steps, darkest to lightest: lightness moved this share of the
    /// way towards black (negative) or white (positive), and chroma scaled. Lighter
    /// tints are a little softer, as pale colours look best less intense.
    static let monochromeSteps: [(lightness: Double, chroma: Double)] = [
        (-0.5, 1), (-0.25, 1), (0, 1), (0.35, 0.85), (0.65, 0.7),
    ]

    public func colours(for base: Color32) -> [Color32] {
        let lch = OKLCH(base)
        switch self {
        case .monochromatic:
            return Self.monochromeSteps.map { step in
                if step.lightness == 0 { return base }
                let lightness = step.lightness < 0
                    ? lch.lightness * (1 + step.lightness)
                    : lch.lightness + (1 - lch.lightness) * step.lightness
                return OKLCH(lightness: lightness, chroma: lch.chroma * step.chroma, hue: lch.hue).color
            }
        default:
            return hueOffsets.map { offset in
                guard offset != 0 else { return base }
                var hue = (lch.hue + offset).truncatingRemainder(dividingBy: 360)
                if hue < 0 { hue += 360 }
                return OKLCH(lightness: lch.lightness, chroma: lch.chroma, hue: hue).color
            }
        }
    }

    /// Greys (and black and white) have no hue, so turning it changes nothing.
    public static func hasHue(_ color: Color32) -> Bool {
        OKLCH(color).chroma >= 0.02
    }
}
