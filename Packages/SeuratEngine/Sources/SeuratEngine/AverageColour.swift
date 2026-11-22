import Foundation

/// The colour of an area of a picture, for "Average colour" on a selection.
/// Only pixels that are at least half opaque count, so the see-through corners
/// around a free-form selection are left out.
public enum AverageColour {
    /// sRGB byte → linear light, worked out once.
    private static let linear: [Double] = (0...255).map { value in
        let c = Double(value) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func byte(_ linear: Double) -> UInt8 {
        let c = min(max(linear, 0), 1)
        let encoded = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
        return UInt8((encoded * 255).rounded())
    }

    private static func counts(_ argb: UInt32) -> Bool { argb >> 24 >= 128 }

    /// The light-correct average: the pixels' light mixed together, as if the area
    /// were blurred. Averaging the RGB numbers instead makes mixtures too dark.
    /// Nil if no pixel counts.
    public static func average(of bitmap: Bitmap) -> Color32? {
        var red = 0.0, green = 0.0, blue = 0.0, n = 0
        for argb in bitmap.pixels where counts(argb) {
            red += linear[Int(argb >> 16 & 0xFF)]
            green += linear[Int(argb >> 8 & 0xFF)]
            blue += linear[Int(argb & 0xFF)]
            n += 1
        }
        guard n > 0 else { return nil }
        let count = Double(n)
        return Color32(red: byte(red / count), green: byte(green / count), blue: byte(blue / count))
    }

    /// The colour covering the most of the area: pixels are grouped into 4,096 bins
    /// of near-identical colour, and the fullest bin's colours are averaged. `share`
    /// is the fraction of the area it covers. Nil if no pixel counts.
    public static func mostCommon(in bitmap: Bitmap) -> (color: Color32, share: Double)? {
        var tally = [Int](repeating: 0, count: 4096)
        var sums = [(Int, Int, Int)](repeating: (0, 0, 0), count: 4096)
        var n = 0
        for argb in bitmap.pixels where counts(argb) {
            let r = Int(argb >> 16 & 0xFF), g = Int(argb >> 8 & 0xFF), b = Int(argb & 0xFF)
            let bin = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4)
            tally[bin] += 1
            sums[bin].0 += r
            sums[bin].1 += g
            sums[bin].2 += b
            n += 1
        }
        guard n > 0, let best = tally.indices.max(by: { tally[$0] < tally[$1] }) else { return nil }
        let size = tally[best], sum = sums[best]
        func mean(_ total: Int) -> UInt8 { UInt8((Double(total) / Double(size)).rounded()) }
        return (Color32(red: mean(sum.0), green: mean(sum.1), blue: mean(sum.2)), Double(size) / Double(n))
    }
}
