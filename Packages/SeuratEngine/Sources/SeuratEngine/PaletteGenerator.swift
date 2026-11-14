import Foundation

/// Builds a palette from one reference colour: seven colour families (red to purple),
/// each with five shades from dark to light, all sharing the reference's character.
///
/// The work happens in OKLCH, where equal lightness looks equally light to the eye.
/// Each family takes the same share of the strongest colour available at its hue and
/// lightness as the reference has, so a pastel gives pastels and a vivid colour
/// gives vivid ones. Colourfulness is capped unless the reference is vibrant.
public enum PaletteGenerator {
    public enum Aesthetic: String, Sendable {
        case pastel = "Pastel", vibrant = "Vibrant", rich = "Rich", earthy = "Earthy"
        case muted = "Muted", sophisticated = "Sophisticated"
    }

    public enum Temperature: String, Sendable {
        case warm = "Warm", warmNeutral = "Warm-neutral", neutral = "Neutral"
        case coolNeutral = "Cool-neutral", cool = "Cool"
    }

    public struct Analysis: Equatable, Sendable {
        /// Classic hue in degrees, saturation (HSL) and brightness (HSV), each 0…1.
        public var hue: Double
        public var saturation: Double
        public var brightness: Double
        public var temperature: Temperature
        /// A word or two for how light or deep the colour is.
        public var tone: String
        public var aesthetic: Aesthetic
        /// OKLCH lightness, chroma and hue, and chroma as a share of the most the
        /// screen can show at that lightness and hue.
        public var lightness: Double
        public var chroma: Double
        public var okHue: Double
        public var relativeChroma: Double
    }

    public struct Family: Equatable, Sendable {
        public var name: String
        /// Five shades, darkest first.
        public var shades: [Color32]
    }

    public struct Palette: Equatable, Sendable {
        public var reference: Color32
        public var analysis: Analysis
        public var families: [Family]

        /// The palette as plain text, one line per family.
        public var text: String {
            var lines = ["Reference: \(reference.hexString) (\(analysis.aesthetic.rawValue), \(analysis.temperature.rawValue.lowercased()))"]
            for family in families {
                lines.append("\(family.name): " + family.shades.map(\.hexString).joined(separator: ", "))
            }
            return lines.joined(separator: "\n")
        }
    }

    /// Each family's OKLCH hue.
    public static let families: [(name: String, hue: Double)] = [
        ("Red", 27), ("Orange", 55), ("Yellow", 95), ("Green", 145),
        ("Blue", 255), ("Violet", 293), ("Purple", 328),
    ]

    public static let shadeCount = 5

    public static func analyse(_ color: Color32) -> Analysis {
        let (l, c, h) = oklch(color)
        let relative = c / max(maxChroma(lightness: l, hue: h), 0.001)
        let hsl = HSL(color)
        let brightness = Double(max(color.red, color.green, color.blue)) / 255

        let temperature: Temperature
        if c < 0.03 { temperature = .neutral }
        else if h < 85 || h > 330 { temperature = .warm }
        else if h >= 150 && h <= 300 { temperature = .cool }
        else if h < 150 { temperature = .warmNeutral }
        else { temperature = .coolNeutral }

        let tone = l > 0.8 ? "Light, airy" : l > 0.6 ? "Mid-light" : l > 0.42 ? "Mid-tone" : "Deep"

        let aesthetic: Aesthetic
        if c < 0.03 { aesthetic = l > 0.4 && l < 0.8 ? .sophisticated : .muted }
        // Very light colours can't be strong, so they count as pastel however close
        // to the screen's limit they are.
        else if l > 0.78 { aesthetic = .pastel }
        else if relative > 0.8 && l > 0.45 && c > 0.12 { aesthetic = .vibrant }
        else if l < 0.45 && relative > 0.45 { aesthetic = .rich }
        else if h >= 30 && h <= 110 && l < 0.7 && relative < 0.7 { aesthetic = .earthy }
        else if relative < 0.45 { aesthetic = .muted }
        else { aesthetic = .sophisticated }

        return Analysis(hue: hsl.hue * 360, saturation: hsl.saturation, brightness: brightness,
                        temperature: temperature, tone: tone, aesthetic: aesthetic,
                        lightness: l, chroma: c, okHue: h, relativeChroma: relative)
    }

    public static func palette(for reference: Color32) -> Palette {
        let analysis = analyse(reference)
        // Keep things calm unless the reference is vibrant, but always keep enough
        // colour that the seven families stay distinct, even from a grey.
        var share = analysis.relativeChroma
        if analysis.aesthetic != .vibrant { share = min(share, 0.7) }
        share = max(share, analysis.chroma < 0.03 ? 0.16 : 0.22)
        let cap: Double = switch analysis.aesthetic {
        case .vibrant: 0.4
        case .pastel: 0.12
        default: 0.16
        }

        // Five lightness steps around the reference, at least 0.45 apart end to end.
        let span = 0.45, floor = 0.27, ceiling = 0.95
        var low = max(floor, analysis.lightness - 0.3)
        var high = min(ceiling, analysis.lightness + 0.22)
        if high - low < span {
            low = max(floor, low - (span - (high - low)) / 2)
            high = min(ceiling, low + span)
            low = high - span
        }

        // Warm references pull every family a little warmer; cool ones, cooler.
        let nudge: Double = analysis.temperature == .warm ? -4 : analysis.temperature == .cool ? 4 : 0
        let families = Self.families.map { name, familyHue -> Family in
            let hue = (familyHue + nudge + 360).truncatingRemainder(dividingBy: 360)
            let shades = (0..<shadeCount).map { step -> Color32 in
                let lightness = low + (high - low) * Double(step) / Double(shadeCount - 1)
                let chroma = min(cap, share * maxChroma(lightness: lightness, hue: hue))
                return color(lightness: lightness, chroma: chroma, hue: hue)
            }
            return Family(name: name, shades: shades)
        }
        return Palette(reference: reference, analysis: analysis, families: families)
    }

    // MARK: - OKLCH

    static func oklch(_ color: Color32) -> (Double, Double, Double) {
        let r = linear(color.red), g = linear(color.green), b = linear(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        var hue = atan2(bb, a) * 180 / .pi
        if hue < 0 { hue += 360 }
        return (lightness, hypot(a, bb), hue)
    }

    /// Linear sRGB for an OKLCH colour; may fall outside 0…1.
    static func linearRGB(lightness: Double, chroma: Double, hue: Double) -> (Double, Double, Double) {
        let a = chroma * cos(hue * .pi / 180), b = chroma * sin(hue * .pi / 180)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }

    /// The most chroma the screen can show at this lightness and hue.
    static func maxChroma(lightness: Double, hue: Double) -> Double {
        var low = 0.0, high = 0.4
        for _ in 0..<22 {
            let mid = (low + high) / 2
            let (r, g, b) = linearRGB(lightness: lightness, chroma: mid, hue: hue)
            let fits = [r, g, b].allSatisfy { $0 >= -0.0005 && $0 <= 1.0005 }
            if fits { low = mid } else { high = mid }
        }
        return low
    }

    static func color(lightness: Double, chroma: Double, hue: Double) -> Color32 {
        let chroma = min(chroma, maxChroma(lightness: lightness, hue: hue))
        let (r, g, b) = linearRGB(lightness: lightness, chroma: chroma, hue: hue)
        return Color32(red: byte(r), green: byte(g), blue: byte(b))
    }

    private static func linear(_ channel: UInt8) -> Double {
        let c = Double(channel) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func byte(_ linear: Double) -> UInt8 {
        let c = max(0, linear)
        let encoded = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
        return UInt8((min(1, max(0, encoded)) * 255).rounded())
    }
}
