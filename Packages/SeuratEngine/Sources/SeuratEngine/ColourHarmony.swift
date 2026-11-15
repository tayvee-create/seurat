import Foundation

/// Colour-theory harmonies of one base colour, worked out on the 360° HSL colour
/// wheel. Each harmony's colours keep the base's saturation and lightness and turn
/// its hue, except Monochromatic, which keeps the hue and varies the other two.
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

    /// Monochromatic steps, darkest to lightest: lightness moved this share of the
    /// way towards black (negative) or white (positive), and saturation scaled.
    /// Darker shades get a little richer and lighter tints a little softer.
    static let monochromeSteps: [(lightness: Double, saturation: Double)] = [
        (-0.5, 1.1), (-0.25, 1.05), (0, 1), (0.35, 0.9), (0.65, 0.8),
    ]

    public func colours(for base: Color32) -> [Color32] {
        let hsl = HSL(base)
        switch self {
        case .monochromatic:
            return Self.monochromeSteps.map { step in
                if step.lightness == 0 { return base }
                let lightness = step.lightness < 0
                    ? hsl.luminance * (1 + step.lightness)
                    : hsl.luminance + (1 - hsl.luminance) * step.lightness
                return HSL(hue: hsl.hue, saturation: min(1, hsl.saturation * step.saturation),
                           luminance: lightness).color
            }
        default:
            return hueOffsets.map { offset in
                guard offset != 0 else { return base }
                var hue = (hsl.hue + offset / 360).truncatingRemainder(dividingBy: 1)
                if hue < 0 { hue += 1 }
                return HSL(hue: hue, saturation: hsl.saturation, luminance: hsl.luminance).color
            }
        }
    }

    /// Greys (and black and white) have no hue, so turning it changes nothing.
    public static func hasHue(_ color: Color32) -> Bool {
        HSL(color).saturation >= 0.02 && color != .black && color != .white
    }
}
