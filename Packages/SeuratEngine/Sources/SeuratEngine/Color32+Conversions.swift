import Foundation

/// Hue, saturation and luminance, each 0…1. The Edit Colours dialog shows them on
/// the classic 0–240 scale.
public struct HSL: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var luminance: Double

    public init(hue: Double, saturation: Double, luminance: Double) {
        self.hue = hue
        self.saturation = saturation
        self.luminance = luminance
    }

    public init(_ color: Color32) {
        let r = Double(color.red) / 255, g = Double(color.green) / 255, b = Double(color.blue) / 255
        let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
        luminance = (maxC + minC) / 2
        guard delta > 0 else {
            hue = 0
            saturation = 0
            return
        }
        saturation = luminance <= 0.5 ? delta / (maxC + minC) : delta / (2 - maxC - minC)
        let h: Double
        switch maxC {
        case r: h = (g - b) / delta + (g < b ? 6 : 0)
        case g: h = (b - r) / delta + 2
        default: h = (r - g) / delta + 4
        }
        hue = h / 6
    }

    public var color: Color32 {
        guard saturation > 0 else {
            let v = Self.byte(luminance)
            return Color32(red: v, green: v, blue: v)
        }
        let q = luminance < 0.5 ? luminance * (1 + saturation) : luminance + saturation - luminance * saturation
        let p = 2 * luminance - q
        func channel(_ t: Double) -> Double {
            var t = t
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        return Color32(red: Self.byte(channel(hue + 1 / 3)), green: Self.byte(channel(hue)), blue: Self.byte(channel(hue - 1 / 3)))
    }

    private static func byte(_ value: Double) -> UInt8 {
        UInt8((min(max(value, 0), 1) * 255).rounded())
    }
}

extension Color32 {
    /// "#RRGGBB".
    public var hexString: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    /// Parses "#RRGGBB", "RRGGBB", "#RGB" or "RGB", ignoring case and surrounding spaces.
    public init?(hex: String) {
        var digits = hex.trimmingCharacters(in: .whitespaces)
        if digits.hasPrefix("#") { digits.removeFirst() }
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        self.init(argb: 0xFF00_0000 | value)
    }
}
