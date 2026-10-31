import Foundation

/// Whole-image transforms, used on the picture and on selections. Selections can
/// hold see-through pixels (alpha 0) outside a free-form outline; transforms carry
/// them along, and pixels that land outside the source come out see-through too.
extension Bitmap {
    /// A see-through bitmap, for building selections and transform results.
    static func transparent(width: Int, height: Int) -> Bitmap {
        Bitmap(width: width, height: height, fill: Color32(argb: 0))
    }

    public enum Rotation: Sendable {
        case right, left, halfTurn
    }

    public func rotated(_ rotation: Rotation) -> Bitmap {
        let quarter = rotation != .halfTurn
        var out = Bitmap.transparent(width: quarter ? height : width, height: quarter ? width : height)
        for y in 0..<height {
            for x in 0..<width {
                let (nx, ny): (Int, Int)
                switch rotation {
                case .right: (nx, ny) = (height - 1 - y, x)
                case .left: (nx, ny) = (y, width - 1 - x)
                case .halfTurn: (nx, ny) = (width - 1 - x, height - 1 - y)
                }
                out.pixels[ny * out.width + nx] = pixels[y * width + x]
            }
        }
        return out
    }

    public func flipped(horizontally: Bool) -> Bitmap {
        var out = self
        for y in 0..<height {
            for x in 0..<width {
                let (sx, sy) = horizontally ? (width - 1 - x, y) : (x, height - 1 - y)
                out.pixels[y * width + x] = pixels[sy * width + sx]
            }
        }
        return out
    }

    /// Stretched or squashed to a new size: nearest-neighbour when pixel-sharp,
    /// bilinear when smooth.
    public func resized(width newWidth: Int, height newHeight: Int, smooth: Bool) -> Bitmap {
        let newWidth = max(newWidth, 1), newHeight = max(newHeight, 1)
        if newWidth == width, newHeight == height { return self }
        var out = Bitmap.transparent(width: newWidth, height: newHeight)
        let sx = Double(width) / Double(newWidth), sy = Double(height) / Double(newHeight)
        for y in 0..<newHeight {
            for x in 0..<newWidth {
                out.pixels[y * newWidth + x] = smooth
                    ? sampleBilinear((Double(x) + 0.5) * sx - 0.5, (Double(y) + 0.5) * sy - 0.5)
                    : sampleNearest((Double(x) + 0.5) * sx, (Double(y) + 0.5) * sy)
            }
        }
        return out
    }

    /// Slanted sideways by `horizontal` degrees (rows slide right going down) and then
    /// vertically by `vertical` degrees (columns slide down going right). The result
    /// grows to fit; uncovered corners are see-through. Angles are clamped to ±89°.
    public func skewed(horizontal: Double, vertical: Double, smooth: Bool) -> Bitmap {
        var result = self
        if horizontal != 0 { result = result.skewedSideways(by: horizontal, smooth: smooth) }
        if vertical != 0 { result = result.rotated(.right).skewedSideways(by: -vertical, smooth: smooth).rotated(.left) }
        return result
    }

    private func skewedSideways(by degrees: Double, smooth: Bool) -> Bitmap {
        let t = tan(min(max(degrees, -89), 89) * .pi / 180)
        let extra = Int((Double(height - 1) * abs(t)).rounded(.up))
        var out = Bitmap.transparent(width: width + extra, height: height)
        for y in 0..<height {
            // How far this row moves right; rows always move within [0, extra].
            let shift = t >= 0 ? Double(y) * t : Double(y - (height - 1)) * t
            for x in 0..<out.width {
                let srcX = Double(x) - shift
                out.pixels[y * out.width + x] = smooth ? sampleBilinear(srcX, Double(y)) : sampleNearest(srcX + 0.5, Double(y) + 0.5)
            }
        }
        return out
    }

    /// The pixels in `rect`; any part outside the image is see-through.
    public func cropped(to rect: PixelRect) -> Bitmap {
        var out = Bitmap.transparent(width: rect.width, height: rect.height)
        for y in 0..<rect.height {
            let sy = rect.minY + y
            guard sy >= 0, sy < height else { continue }
            for x in 0..<rect.width {
                let sx = rect.minX + x
                guard sx >= 0, sx < width else { continue }
                out.pixels[y * rect.width + x] = pixels[sy * width + sx]
            }
        }
        return out
    }

    /// The picture on a canvas of a new size, anchored at the top-left as in Paint:
    /// shrinking cuts off the right and bottom, growing adds `fill` there.
    public func withCanvasSize(width newWidth: Int, height newHeight: Int, fill: Color32) -> Bitmap {
        var out = Bitmap(width: max(newWidth, 1), height: max(newHeight, 1), fill: fill)
        let rows = min(height, out.height), columns = min(width, out.width)
        for y in 0..<rows {
            out.pixels.replaceSubrange(y * out.width ..< y * out.width + columns,
                                       with: pixels[y * width ..< y * width + columns])
        }
        return out
    }

    /// The picture laid over `color`, so the result is fully opaque. Soft edges
    /// (from smooth resizing, skewing or rotating) blend into it.
    public func flattened(onto color: Color32) -> Bitmap {
        var out = self
        let under = color.argb | 0xFF00_0000
        for i in out.pixels.indices {
            out.pixels[i] = Self.composite(out.pixels[i], over: under)
        }
        return out
    }

    /// Stamps `source` with its top-left at `origin`, clipped to this image. Its
    /// see-through pixels are skipped, partly see-through ones (soft edges) are
    /// blended over what's there, and pixels of `transparentColor` (the
    /// transparent-selection option) are skipped too.
    public mutating func stamp(_ source: Bitmap, at origin: PixelPoint, transparentColor: Color32? = nil) {
        let skip = transparentColor.map { $0.argb & 0x00FF_FFFF }
        for y in 0..<source.height {
            let ty = origin.y + y
            guard ty >= 0, ty < height else { continue }
            for x in 0..<source.width {
                let tx = origin.x + x
                guard tx >= 0, tx < width else { continue }
                let pixel = source.pixels[y * source.width + x]
                guard pixel >> 24 > 0, skip != Self.unpremultipliedRGB(pixel) else { continue }
                let i = ty * width + tx
                pixels[i] = Self.composite(pixel, over: pixels[i])
            }
        }
    }

    /// A premultiplied pixel laid over an opaque one ("source over").
    @inline(__always)
    static func composite(_ source: UInt32, over destination: UInt32) -> UInt32 {
        let alpha = source >> 24
        if alpha == 0xFF { return source }
        if alpha == 0 { return destination | 0xFF00_0000 }
        let remaining = 255 - alpha
        func channel(_ shift: UInt32) -> UInt32 {
            let s = (source >> shift) & 0xFF, d = (destination >> shift) & 0xFF
            return min(s + (d * remaining + 127) / 255, 255) << shift
        }
        return 0xFF00_0000 | channel(16) | channel(8) | channel(0)
    }

    /// The colour of a premultiplied pixel with its alpha divided back out, as 0xRRGGBB.
    @inline(__always)
    static func unpremultipliedRGB(_ pixel: UInt32) -> UInt32 {
        let alpha = pixel >> 24
        guard alpha < 0xFF else { return pixel & 0x00FF_FFFF }
        guard alpha > 0 else { return 0 }
        func channel(_ shift: UInt32) -> UInt32 {
            min((((pixel >> shift) & 0xFF) * 255 + alpha / 2) / alpha, 255) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    // MARK: Sampling

    private func sampleNearest(_ x: Double, _ y: Double) -> UInt32 {
        let ix = Int(x.rounded(.down)), iy = Int(y.rounded(.down))
        guard ix >= 0, iy >= 0, ix < width, iy < height else { return 0 }
        return pixels[iy * width + ix]
    }

    /// Bilinear blend of the four nearest pixel centres. Pixels are stored
    /// premultiplied, so blending channel by channel is correct, see-through included.
    private func sampleBilinear(_ x: Double, _ y: Double) -> UInt32 {
        let x0 = Int(x.rounded(.down)), y0 = Int(y.rounded(.down))
        let fx = x - Double(x0), fy = y - Double(y0)
        func at(_ px: Int, _ py: Int) -> UInt32 {
            px >= 0 && py >= 0 && px < width && py < height ? pixels[py * width + px] : 0
        }
        let p00 = at(x0, y0), p10 = at(x0 + 1, y0), p01 = at(x0, y0 + 1), p11 = at(x0 + 1, y0 + 1)
        var result: UInt32 = 0
        for shift in stride(from: 0, through: 24, by: 8) {
            func c(_ p: UInt32) -> Double { Double((p >> UInt32(shift)) & 0xFF) }
            let top = c(p00) * (1 - fx) + c(p10) * fx
            let bottom = c(p01) * (1 - fx) + c(p11) * fx
            let value = UInt32(min(max((top * (1 - fy) + bottom * fy).rounded(), 0), 255))
            result |= value << UInt32(shift)
        }
        return result
    }
}
