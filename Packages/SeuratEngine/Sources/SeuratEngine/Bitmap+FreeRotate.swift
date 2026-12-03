import Foundation

/// Rotating by any angle, for straightening photos and tilting pictures.
extension Bitmap {
    /// Turned `degrees` clockwise about its centre. The result grows to fit the
    /// turned picture, and the uncovered corners are see-through. With `trimmed`,
    /// the result is instead the largest piece of the turned picture, the same
    /// shape as the original, with no corners showing: what straightening a photo needs.
    public func rotated(byDegrees degrees: Double, smooth: Bool, trimmed: Bool = false) -> Bitmap {
        // Whole quarter turns are exact.
        let turns = degrees / 90
        if turns == turns.rounded() {
            switch (Int(turns) % 4 + 4) % 4 {
            case 1: return rotated(.right)
            case 2: return rotated(.halfTurn)
            case 3: return rotated(.left)
            default: return self
            }
        }
        let size = Self.rotatedSize(width: width, height: height, degrees: degrees, trimmed: trimmed)
        let radians = degrees * .pi / 180, c = cos(radians), s = sin(radians)
        var out = Bitmap.transparent(width: size.width, height: size.height)
        let outCentreX = Double(size.width) / 2, outCentreY = Double(size.height) / 2
        let centreX = Double(width) / 2, centreY = Double(height) / 2
        for y in 0..<size.height {
            let dy = Double(y) + 0.5 - outCentreY
            for x in 0..<size.width {
                let dx = Double(x) + 0.5 - outCentreX
                // Back to where this pixel came from (turning anticlockwise; y is down).
                let sx = dx * c + dy * s + centreX, sy = -dx * s + dy * c + centreY
                out.pixels[y * size.width + x] = smooth ? sampleBilinear(sx - 0.5, sy - 0.5) : sampleNearest(sx, sy)
            }
        }
        return out
    }

    /// The size `rotated(byDegrees:smooth:trimmed:)` makes, for showing before rotating.
    public static func rotatedSize(width: Int, height: Int, degrees: Double, trimmed: Bool) -> (width: Int, height: Int) {
        let turns = degrees / 90
        if turns == turns.rounded() {
            return Int(turns) % 2 == 0 ? (width, height) : (height, width)
        }
        let radians = degrees * .pi / 180, c = abs(cos(radians)), s = abs(sin(radians))
        let w = Double(width), h = Double(height)
        if trimmed {
            // The biggest centred box of the same shape whose corners stay inside.
            let scale = min(1, w / (w * c + h * s), h / (w * s + h * c))
            // A pixel less all round, so no soft corner edge creeps in.
            return (max(1, Int((w * scale).rounded(.down)) - 2), max(1, Int((h * scale).rounded(.down)) - 2))
        }
        // Tiny tolerances keep float noise from adding a pixel.
        return (max(1, Int((w * c + h * s - 1e-9).rounded(.up))), max(1, Int((w * s + h * c - 1e-9).rounded(.up))))
    }
}
