import Foundation

/// A colour in OKLCH: perceived lightness (0 black … 1 white), chroma (0 grey, up to
/// about 0.37 for the most vivid screen colours) and hue in degrees. Unlike HSL,
/// equal lightness looks equally light whatever the hue, so turning the hue keeps a
/// colour's brightness.
public struct OKLCH: Equatable, Sendable {
    public var lightness: Double
    public var chroma: Double
    public var hue: Double

    public init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }

    public init(_ color: Color32) {
        let r = Self.linear(color.red), g = Self.linear(color.green), b = Self.linear(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        chroma = hypot(a, bb)
        var h = atan2(bb, a) * 180 / .pi
        if h < 0 { h += 360 }
        hue = h
    }

    /// The nearest colour the screen can show: lightness and hue are kept and only
    /// the chroma comes down, so brightness never shifts.
    public var color: Color32 {
        let l = min(max(lightness, 0), 1)
        let c = min(max(chroma, 0), Self.maxChroma(lightness: l, hue: hue))
        let (r, g, b) = Self.linearRGB(lightness: l, chroma: c, hue: hue)
        return Color32(red: Self.byte(r), green: Self.byte(g), blue: Self.byte(b))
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
    public static func maxChroma(lightness: Double, hue: Double) -> Double {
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

    private static func byte(_ linear: Double) -> UInt8 {
        let c = max(0, linear)
        let encoded = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
        return UInt8((min(1, max(0, encoded)) * 255).rounded())
    }
}
