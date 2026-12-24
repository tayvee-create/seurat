/// Ways to hide part of a picture, such as a name or a face in a screenshot. They
/// work on a selection's pixels: anything see-through (outside a free-form outline)
/// stays see-through and doesn't bleed into the rest.
extension Bitmap {
    public enum Hiding: Sendable {
        /// Softly smeared. Large, clear text can sometimes be guessed at.
        case blur
        /// Big single-colour squares.
        case pixelate
        /// Solid black: nothing of what was there is left.
        case blackOut
    }

    /// The pixels hidden, by more the bigger the selection, as what's being hidden
    /// tends to be bigger too.
    public func hidden(by hiding: Hiding) -> Bitmap {
        let side = min(width, height)
        switch hiding {
        case .blur: return blurred(radius: max(side / 6, 8))
        case .pixelate: return pixelated(blockSize: max(side / 5, 12))
        case .blackOut: return blackedOut()
        }
    }

    func blackedOut() -> Bitmap {
        var out = self
        for i in out.pixels.indices where out.pixels[i] >> 24 != 0 { out.pixels[i] = Color32.black.argb }
        return out
    }

    /// Squares of `blockSize` pixels, each the average colour of what it covers.
    func pixelated(blockSize: Int) -> Bitmap {
        let block = max(blockSize, 1)
        var out = self
        for top in stride(from: 0, to: height, by: block) {
            for left in stride(from: 0, to: width, by: block) {
                let bottom = min(top + block, height), right = min(left + block, width)
                var a = 0, r = 0, g = 0, b = 0
                for y in top..<bottom {
                    for x in left..<right {
                        let p = pixels[y * width + x]
                        a += Int(p >> 24); r += Int(p >> 16 & 0xFF); g += Int(p >> 8 & 0xFF); b += Int(p & 0xFF)
                    }
                }
                guard a > 0 else { continue }
                for y in top..<bottom {
                    for x in left..<right {
                        out.pixels[y * width + x] = Self.pixel(alpha: pixels[y * width + x] >> 24, r, g, b, per: a)
                    }
                }
            }
        }
        return out
    }

    /// Blurred by averaging each pixel with those up to `radius` away, three times
    /// over, which comes close to a Gaussian blur and takes the same time however
    /// big the radius is.
    func blurred(radius: Int) -> Bitmap {
        guard radius > 0 else { return self }
        var source = pixels.map { SIMD4<Float>(Float($0 >> 24), Float($0 >> 16 & 0xFF), Float($0 >> 8 & 0xFF), Float($0 & 0xFF)) }
        var target = source
        for _ in 0..<3 {
            for y in 0..<height {
                Self.boxBlur(source, into: &target, start: y * width, step: 1, count: width, radius: radius)
            }
            for x in 0..<width {
                Self.boxBlur(target, into: &source, start: x, step: width, count: height, radius: radius)
            }
        }
        var out = self
        for i in out.pixels.indices {
            let sum = source[i]
            guard sum[0] > 0 else { continue }
            // Fixed point, so the division below is the same as the squares' one.
            out.pixels[i] = Self.pixel(alpha: pixels[i] >> 24, Int(sum[1] * 256), Int(sum[2] * 256), Int(sum[3] * 256),
                                       per: max(Int(sum[0] * 256), 1))
        }
        return out
    }

    /// One row or column averaged over a window that slides along it. Past the
    /// ends counts as see-through, which the division by alpha afterwards allows for.
    private static func boxBlur(_ source: [SIMD4<Float>], into target: inout [SIMD4<Float>], start: Int, step: Int,
                                count: Int, radius: Int) {
        func at(_ i: Int) -> SIMD4<Float> { i >= 0 && i < count ? source[start + i * step] : SIMD4() }
        var sum = SIMD4<Float>()
        for i in -radius...radius { sum += at(i) }
        let share = 1 / Float(2 * radius + 1)
        for i in 0..<count {
            target[start + i * step] = sum * share
            sum += at(i + radius + 1) - at(i - radius)
        }
    }

    /// The colour of `r`, `g`, `b` (premultiplied sums) over a total alpha of `total`,
    /// at the pixel's own alpha, premultiplied again.
    private static func pixel(alpha: UInt32, _ r: Int, _ g: Int, _ b: Int, per total: Int) -> UInt32 {
        func channel(_ sum: Int) -> UInt32 { UInt32(min(max((sum * Int(alpha) + total / 2) / total, 0), Int(alpha))) }
        return alpha << 24 | channel(r) << 16 | channel(g) << 8 | channel(b)
    }
}
