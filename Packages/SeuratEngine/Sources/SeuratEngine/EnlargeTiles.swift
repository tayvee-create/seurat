/// Runs a 4× enlarging model over a picture of any size. The model takes fixed
/// 256 × 256 tiles, so the picture is cut into overlapping tiles, each enlarged,
/// and only each tile's middle kept: the overlap gives every kept pixel its
/// surroundings, so the seams don't show. Edges are padded by repeating the edge
/// pixels.
public enum EnlargeTiles {
    /// The model's tile size, in pixels before enlarging.
    public static let tile = 256
    /// How much of each tile's edge is only context, thrown away after enlarging.
    public static let margin = 16
    /// How many times bigger the model makes things.
    public static let scale = 4
    /// The part of each tile that's kept.
    static var step: Int { tile - 2 * margin }

    /// How many tiles `image` takes, for progress.
    public static func tileCount(width: Int, height: Int) -> Int {
        ((width + step - 1) / step) * ((height + step - 1) / step)
    }

    /// `image` enlarged 4×. `enlargeTile` turns a 256 × 256 opaque tile into its
    /// 1024 × 1024 enlargement; `progress` hears the fraction done after each tile.
    public static func enlarge(_ image: Bitmap, progress: (Double) -> Void = { _ in },
                               enlargeTile: (Bitmap) throws -> Bitmap) rethrows -> Bitmap {
        let columns = (image.width + step - 1) / step, rows = (image.height + step - 1) / step
        // The picture with `margin` of repeated edge all round, and enough on the
        // right and bottom for whole tiles.
        let paddedWidth = columns * step + 2 * margin, paddedHeight = rows * step + 2 * margin
        var padded = Bitmap(width: paddedWidth, height: paddedHeight)
        for y in 0..<paddedHeight {
            let sy = min(max(y - margin, 0), image.height - 1)
            for x in 0..<paddedWidth {
                let sx = min(max(x - margin, 0), image.width - 1)
                padded.pixels[y * paddedWidth + x] = image.pixels[sy * image.width + sx]
            }
        }

        var out = Bitmap(width: image.width * scale, height: image.height * scale)
        let keep = step * scale, skip = margin * scale
        var done = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let piece = padded.cropped(to: PixelRect(origin: PixelPoint(x: column * step, y: row * step),
                                                         width: tile, height: tile))
                let big = try enlargeTile(piece)
                precondition(big.width == tile * scale && big.height == tile * scale, "The model makes 1024 × 1024 tiles")
                // Copy the tile's middle into place, clipped to the picture.
                let left = column * keep, top = row * keep
                let width = min(keep, out.width - left), height = min(keep, out.height - top)
                for y in 0..<height {
                    let from = (skip + y) * big.width + skip, to = (top + y) * out.width + left
                    out.pixels.replaceSubrange(to ..< to + width, with: big.pixels[from ..< from + width])
                }
                done += 1
                progress(Double(done) / Double(rows * columns))
            }
        }
        return out
    }

    /// Gives `enlarged` the see-through parts of `original` (outside a free-form
    /// selection, say), smoothly scaled up, since the model only sees colour.
    public static func withCoverage(of original: Bitmap, on enlarged: Bitmap) -> Bitmap {
        guard original.pixels.contains(where: { $0 >> 24 != 0xFF }) else { return enlarged }
        // Bilinear on the alpha alone, holding the edge pixels outwards so the
        // picture's own border doesn't fade.
        let sx = Double(original.width) / Double(enlarged.width), sy = Double(original.height) / Double(enlarged.height)
        func alpha(_ x: Int, _ y: Int) -> Double {
            Double(original.pixels[min(max(y, 0), original.height - 1) * original.width + min(max(x, 0), original.width - 1)] >> 24)
        }
        var out = enlarged
        for y in 0..<out.height {
            let fy = (Double(y) + 0.5) * sy - 0.5, y0 = Int(fy.rounded(.down)), ty = fy - Double(y0)
            for x in 0..<out.width {
                let fx = (Double(x) + 0.5) * sx - 0.5, x0 = Int(fx.rounded(.down)), tx = fx - Double(x0)
                let top = alpha(x0, y0) * (1 - tx) + alpha(x0 + 1, y0) * tx
                let bottom = alpha(x0, y0 + 1) * (1 - tx) + alpha(x0 + 1, y0 + 1) * tx
                let a = UInt8(min(max((top * (1 - ty) + bottom * ty).rounded(), 0), 255))
                let i = y * out.width + x
                out.pixels[i] = SubjectCutout.scaled(out.pixels[i] | 0xFF00_0000, by: a)
            }
        }
        return out
    }
}
