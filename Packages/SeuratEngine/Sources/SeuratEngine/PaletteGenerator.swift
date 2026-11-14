import Foundation

/// Builds a palette from one reference colour: twelve colours round the colour wheel
/// with the reference's own saturation and luminance (so the same Sat and Lum the
/// Edit Colours dialog shows), each with lighter and darker shades.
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

    /// One hue: the matched colour, then its shades, lightest to darkest.
    public struct Column: Equatable, Sendable {
        public var name: String
        public var matched: Color32
        public var shades: [Color32]
    }

    public struct Palette: Equatable, Sendable {
        public var reference: Color32
        public var analysis: Analysis
        /// The saturation and luminance every matched colour shares.
        public var hsl: HSL
        public var columns: [Column]

        /// Greys have no hue, so every matched colour comes out the same.
        public var isGrey: Bool { hsl.saturation < 0.02 }

        /// The palette as plain text: the matched colours, then each row of shades.
        public var text: String {
            var lines = ["Reference: \(reference.hexString) (sat \(Int((hsl.saturation * 240).rounded())), lum \(Int((hsl.luminance * 240).rounded())) of 240)"]
            lines.append("Matched: " + columns.map { "\($0.name) \($0.matched.hexString)" }.joined(separator: ", "))
            for (row, label) in PaletteGenerator.shadeNames.enumerated() {
                lines.append("\(label): " + columns.map { $0.shades[row].hexString }.joined(separator: ", "))
            }
            return lines.joined(separator: "\n")
        }
    }

    public static let hueCount = 12
    /// Names for the twelve 30° slots of the wheel, starting at red.
    public static let hueNames = ["Red", "Orange", "Yellow", "Lime", "Green", "Spring green",
                                  "Cyan", "Azure", "Blue", "Violet", "Magenta", "Rose"]
    /// The shade rows: luminance moved this share of the way to white, or to black.
    public static let lighter: [Double] = [0.6, 0.3]
    public static let darker: [Double] = [0.3, 0.6]
    public static let shadeNames = ["Lightest", "Lighter", "Darker", "Darkest"]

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
        let hsl = HSL(reference)
        // Twelve hues 30° apart, one of them the reference's own, in wheel order.
        let hues = (0..<hueCount).map { step in
            (hsl.hue + Double(step) / Double(hueCount)).truncatingRemainder(dividingBy: 1)
        }
        let columns = hues.sorted().map { hue -> Column in
            let isReference = abs(hue - hsl.hue) < 1e-9
            let matched = isReference ? reference
                : HSL(hue: hue, saturation: hsl.saturation, luminance: hsl.luminance).color
            func shade(_ luminance: Double) -> Color32 {
                HSL(hue: hue, saturation: hsl.saturation, luminance: luminance).color
            }
            let shades = lighter.map { shade(hsl.luminance + (1 - hsl.luminance) * $0) }
                + darker.map { shade(hsl.luminance * (1 - $0)) }
            let name = hueNames[Int((hue * Double(hueCount)).rounded()) % hueCount]
            return Column(name: name, matched: matched, shades: shades)
        }
        return Palette(reference: reference, analysis: analyse(reference), hsl: hsl, columns: columns)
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

    private static func linear(_ channel: UInt8) -> Double {
        let c = Double(channel) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
}
